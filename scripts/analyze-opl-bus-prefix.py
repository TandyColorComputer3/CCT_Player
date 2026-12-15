#!/usr/bin/env python3
"""Compare a MAME OPL bus capture with a locally supplied VGM/CCT track.

Captures must include MPI writes, ordered address/data port writes and times.
The result is an event-prefix and relative-timing check, not an audio test.
"""
import argparse
import csv
import json
import runpy
import statistics
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('track', type=Path)
parser.add_argument('capture', type=Path)
parser.add_argument('--after', type=float, default=0,
                    help='ignore bus writes before this emulated time')
parser.add_argument('--before', type=float, default=float('inf'),
                    help='exclude this time and all later writes for a fresh launch')
parser.add_argument('--stock-mpi', action='store_true',
                    help='require stock Mega Mini select/pair/restore for one probe launch')
parser.add_argument('--single-track', action='store_true',
                    help='also require the exact startup and terminal mute sequences')
args = parser.parse_args()
opl = runpy.run_path(str(Path(__file__).with_name('analyze-opl-irq.py')))
mode, expected, duration = opl['decode'](args.track)
if not expected:
    raise SystemExit('track contains no OPL writes')
select = None
latches = {}
actual = []
# In this stock EmuDsk probe the initial reset reads FF54, which is
# absent from the write trace. Only that first selection has no pair.
transaction = []
min_gap = min_hold = float('inf')
resets = 0
with args.capture.open(newline='') as stream:
    for row in csv.DictReader(stream):
        kind = row['kind']
        if kind not in ('write', 'mpi'):
            continue
        address = int(row['address'], 16)
        value = int(row['value'], 16)
        # Other slots share these addresses. FF51 also sees writes with
        # slot $33 restored. Check every MPI change and all selected I/O.
        if (args.stock_mpi and (kind == 'mpi' or select == 0x34)
                and args.after <= float(row['time']) < args.before):
            if (address, value) == (0xff7f, 0x33):
                if len(transaction) == 1 and not resets and not actual:
                    resets += 1
                elif (len(transaction) == 3 and transaction[1][0] in (0xff50, 0xff52)
                      and transaction[2][0] == transaction[1][0] + 1):
                    min_gap = min(min_gap, transaction[2][1] - transaction[1][1])
                    min_hold = min(min_hold, float(row['time']) - transaction[2][1])
                else:
                    raise SystemExit(f"unexpected MPI transaction at {row['time']}")
                transaction.clear()
            else:
                if not transaction and (address, value) != (0xff7f, 0x34):
                    raise SystemExit(f"missing MPI selection at {row['time']}")
                transaction.append((address, float(row['time'])))
        if kind == 'mpi':
            select = value
        elif select is not None and select & 15 == 4:
            if address in (0xff50, 0xff52):
                latches[address] = value
            elif address in (0xff51, 0xff53) and address - 1 in latches:
                time = float(row['time'])
                if args.after <= time < args.before:
                    actual.append((time, (address - 0xff51)//2,
                                   latches[address - 1], value))
want = [v[:3] for v in expected]
sequence = [v[1:] for v in actual]
needle = want[:min(8, len(want))]
best_start, best_count = None, 0
starts = range(len(sequence))
if args.single_track:
    # A stop during the first long rest can leave just one source write.
    # The verified startup fixes its position. Keep requiring the full
    # song for a successful exit, even when the partial prefix is exact.
    setup = opl['MUTE'] + [(1, 4, 0), (1, 5, mode)]
    starts = (len(setup),)
    needle = want[:1]
for i in starts:
    # Repeated register patterns can match at every other write. Once the
    # remaining suffix cannot improve the first best match, stop searching.
    if min(len(want), len(sequence)-i) <= best_count:
        break
    if sequence[i:i+len(needle)] != needle:
        continue
    count = 0
    while count < len(want) and i+count < len(sequence) and sequence[i+count] == want[count]:
        count += 1
    if count > best_count:
        best_start, best_count = i, count
result = {'source_writes': len(want), 'matched_prefix': best_count,
          'complete_ordered': best_count == len(want), 'source_seconds': duration/44100}
if args.stock_mpi:
    if transaction or resets != 1 or not actual or min(min_gap, min_hold) <= 0:
        raise SystemExit('incomplete stock MPI trace')
    result.update(mpi_pairs=len(actual), min_address_data_us=min_gap*1e6,
                  min_data_restore_us=min_hold*1e6)
if args.single_track:
    mute = opl['MUTE']
    tail = sequence[len(setup)+best_count:]
    groups = len(tail)//len(mute)
    result.update(startup_ok=sequence[:len(setup)] == setup and best_start == len(setup),
                  terminal_mute_ok=groups > 0 and tail == mute*groups)
if best_count:
    music = actual[best_start:best_start+best_count]
    lateness = [(out[0]-music[0][0])-(exp[3]-expected[0][3])/44100
                for out, exp in zip(music, expected)]
    ordered_lateness = sorted(lateness)
    def percentile(fraction):
        return ordered_lateness[round((len(ordered_lateness)-1)*fraction)]
    result.update(first_write=music[0][0], last_write=music[-1][0],
                  source_first_to_last_write_seconds=(expected[best_count-1][3]-expected[0][3])/44100,
                  output_first_to_last_write_seconds=music[-1][0]-music[0][0],
                  endpoint_drift_ms=1000*lateness[-1],
                  max_relative_lateness_ms=1000*max(lateness),
                  median_relative_lateness_ms=1000*statistics.median(lateness),
                  p95_relative_lateness_ms=1000*percentile(.95),
                  p99_relative_lateness_ms=1000*percentile(.99),
                  relative_late_over_1_tick=sum(x > 1/60 for x in lateness),
                  relative_lateness_origin='first matching source/output write')
    if args.single_track and result['terminal_mute_ok'] and result['startup_ok']:
        result['last_write_to_mute_ms'] = (actual[len(setup)+best_count][0]-music[-1][0])*1000
    if args.single_track:
        # Keep setup cost in all original fields. Also measure from the
        # first melodic key-on to distinguish setup delay from musical drift.
        for i, (_, reg, value, _) in enumerate(expected[:best_count]):
            if 0xb0 <= reg <= 0xb8 and value & 0x20:
                relative = [v-lateness[i] for v in lateness[i:]]
                result.update(first_melodic_key=music[i][0], setup_writes=i,
                              setup_ms=(music[i][0]-music[0][0])*1000,
                              key_relative_endpoint_ms=relative[-1]*1000,
                              key_relative_min_ms=min(relative)*1000,
                              key_relative_p95_ms=sorted(relative)[round((len(relative)-1)*.95)]*1000,
                              key_relative_max_ms=max(relative)*1000)
                break
print(json.dumps(result, indent=2))
if not result['complete_ordered'] or (args.single_track and
        not (result['startup_ok'] and result['terminal_mute_ok'])):
    raise SystemExit(1)

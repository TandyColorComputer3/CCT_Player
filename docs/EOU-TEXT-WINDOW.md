# Fitting the text player to the current window

The earlier display used a fixed cursor position and 32 bar cells.
The new [CCT_Window](../tools/cct-window.inc) helper measures standard
output in user state. It writes nothing, changes no window settings
and uses no keyboard input. The handoff build stays unchanged.

SS.Opt distinguishes SCF from RBF, where the SS.ScSiz number means
disk size. CoWin returns the current working area in X and Y.
When drawing from column zero, use at most X minus one characters
to avoid wrapping. The helper already subtracts that column.
Skip drawing if carry is set. A one-column area has no safe space.
Measure again before redrawing after a resize.

## Test without changing the boot

From the research root with LWASM and ToolShed, assemble the
[test command](../tools/cct-window-test.asm) and check its header.

```sh
mkdir -p build/contrib-window
lwasm --6309 -I. -Itools --format=os9 -o build/contrib-window/winsize tools/cct-window-test.asm
os9 ident build/contrib-window/winsize
```

Use a fresh full CoWin text Shell on a disposable MAME session.
Copy winsize in binary mode to the test disk on /h1 and set its
execute attribute. Only the test command changes CWArea. It restores
the full working dimensions and can leave the cursor at the top.
Run each command after the prompt returns, using a new output file.

```text
/h1/winsize
/h1/winsize >/h1/out
/h1/cctplay /h1/single
```

**PASS for sizing.** Stock EOU, 6309, 2 MiB, GShell, Calculator and
Calendar. The 330-byte probe (CRC C28817) reported 80x25 and PASS
after checking 2,000 working rectangles, including the expected skip
at width one. The redirected run reported Display skipped on standard
error. The extracted file was empty. The unchanged checkpoint player
then completed the short song. Final allocation, DAT, IRQ and service
snapshots matched the initial ones. Boot helper, Startup and OS9Boot
matched. [Local screen](../build/contrib-window/matrix/file.png) and
[run log](../build/contrib-window/matrix/run.log).

This probe tests sizing only. A shared Shell output path alone cannot
distinguish a foreground launch from a background job. The player
must establish foreground ownership separately. Physical hardware,
other window drivers and interactive resizing remain unverified.

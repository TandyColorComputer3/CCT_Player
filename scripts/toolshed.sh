# Sourced by the build and staging scripts. Prefer an explicit override,
# then PATH, then the previous local ToolShed source build location.
tool="${TOOLSHED_OS9:-os9}"
if [[ -z "${TOOLSHED_OS9:-}" ]] && ! command -v os9 >/dev/null 2>&1; then
  tool="$HOME/Documents/Coding/toolshed-2.2/build/unix/os9/os9"
fi
if ! command -v "$tool" >/dev/null 2>&1 || [[ "$tool" == */* && ! -x "$tool" ]]; then
  echo "ToolShed os9 is required. Set TOOLSHED_OS9 or add os9 to PATH." >&2
  exit 1
fi

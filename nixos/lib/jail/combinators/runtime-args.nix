{ combinators }:
with combinators;
include-once "runtime-args"
<| add-runtime ''
  for arg in "$@"; do
    if [[ "$arg" = "--" ]]; then
      shift
      break
    fi
    RUNTIME_ARGS+=("$arg")
    shift
  done
''

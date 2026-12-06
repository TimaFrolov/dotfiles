{
  combinators,
  builtinCombinators,
  wrappers,
}:
with combinators;
compose [
  builtinCombinators.network
  (unsafe-add-raw-args ''--uid "$HOST_UID" --gid "$HOST_GID"'')
  (append-wrapper wrappers.network-filter)
]

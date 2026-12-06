{ combinators }:
path:
with combinators;
compose [
  (readonly path)
  (add-path "${path}/bin")
]

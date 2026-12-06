{ combinators }:
path:
with combinators;
compose [
  (add-runtime "mkdir -p ${escape path}")
  (readwrite path)
]

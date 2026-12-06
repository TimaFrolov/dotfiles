{ combinators, helpers }:
name: path:
with combinators;
let
  realPath = helpers.dataDirSubPath "persistent/${name}/${escape path}";
in
compose [
  (add-runtime "mkdir -p ${realPath}")
  (rw-bind (noescape realPath) path)
]

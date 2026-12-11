pkgs:
let
  ast-grep-skill = pkgs.nv-sources.ast-grep-skill.src;
in
{
  review = ./review.md;
  review-pr-update = ./review-pr-update.md;
  session-audit = ./session-audit;

  ast-grep = "${ast-grep-skill}/ast-grep/skills/ast-grep";
  ast-grep-outline = "${ast-grep-skill}/ast-grep/skills/ast-grep-outline";
}

pkgs:
pkgs.vimPlugins
// {
  neozoom-lua = pkgs.vimUtils.buildVimPlugin {
    name = "NeoZoom.lua";
    pname = "NeoZoom.lua";
    inherit (pkgs.nv-sources.neozoom-lua) src;
  };
  nvim-treesitter = pkgs.vimPlugins.nvim-treesitter.withAllGrammars;
}

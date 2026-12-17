# The modules of the bard, and what each needs: its Lisp, the programs that it runs, and the
# modules that it requires.  A repository names those it uses, and what they need comes along.
let
  modules = {
    login = { lisp = ./login; programs = _: [ ]; uses = [ ]; };
    aws = { lisp = ./aws; programs = pkgs: [ pkgs.awscli2 ]; uses = [ modules.login ]; };
    azure = { lisp = ./azure; programs = pkgs: [ pkgs.azure-cli ]; uses = [ modules.login ]; };
    prometheus = { lisp = ./prometheus; programs = pkgs: [ pkgs.kubectl ]; uses = [ ]; };
    slo = { lisp = ./slo; programs = _: [ ]; uses = [ modules.prometheus ]; };
    steps = { lisp = ./steps; programs = _: [ ]; uses = [ ]; };
    flake = { lisp = ./flake; programs = pkgs: [ pkgs.nix ]; uses = [ modules.steps ]; };
    github = { lisp = ./github; programs = pkgs: [ pkgs.gh ]; uses = [ ]; };
    pages = { lisp = ./pages; programs = pkgs: [ pkgs.git pkgs.gh pkgs.coreutils ]; uses = [ modules.steps ]; };
  };
in
{
  inherit modules;

  # What `concione.lib.object' takes, of the modules USES and of those they use, each once.
  # A module may be of who calls: it is the same three things.
  resolve = pkgs: uses:
    let
      item = module: { key = toString module.lisp; inherit module; };
      all = map (one: one.module) (builtins.genericClosure {
        startSet = map item uses;
        operator = one: map item one.module.uses;
      });
    in
    {
      loadPath = map (module: module.lisp) all;
      programs = builtins.concatMap (module: module.programs pkgs) all;
    };
}

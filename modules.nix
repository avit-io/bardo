# The modules of the bard, in two levels, and what each needs: its Lisp, the programs that it
# runs, and the modules that it requires.  A repository names those it uses, and what they need
# comes along.
let
  # A provider is a technology: it runs programs, and requires no other module.  So it is used
  # alone, and knows none of the concepts.
  provider = lisp: programs: { inherit lisp programs; uses = [ ]; };
  # A concept runs no program of its own.  What binds one to a provider is a module apart, as
  # login-aws: another provider is another module, and the concept is not touched.
  concept = lisp: uses: { inherit lisp uses; programs = _: [ ]; };

  providers = {
    aws = provider ./providers/aws (pkgs: [ pkgs.awscli2 ]);
    azure = provider ./providers/azure (pkgs: [ pkgs.azure-cli ]);
    github = provider ./providers/github (pkgs: [ pkgs.gh pkgs.git pkgs.coreutils ]);
    kubernetes = provider ./providers/kubernetes (pkgs: [ pkgs.kubectl ]);
    nix = provider ./providers/nix (pkgs: [ pkgs.nix ]);
    prometheus = provider ./providers/prometheus (_: [ ]);
  };

  concepts = {
    login = concept ./concepts/login [ ];
    login-aws = concept ./concepts/login-aws [ concepts.login providers.aws ];
    login-azure = concept ./concepts/login-azure [ concepts.login providers.azure ];
    red = concept ./concepts/red [ providers.prometheus ];
    slo = concept ./concepts/slo [ ];
  };
in
{
  inherit providers concepts;
  modules = providers // concepts;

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

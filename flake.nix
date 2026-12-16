{
  description = "Bardo: the value objects every context says the same way, and the song of the others";

  inputs.sinopia.url = "github:avit-io/sinopia";
  inputs.nixpkgs.follows = "sinopia/nixpkgs";

  outputs = { self, nixpkgs, sinopia }:
    let
      # ponytail: x86_64-linux only, like Sinopia and concione; genAttrs over systems when needed.
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; overlays = [ sinopia.overlays.default ]; };
    in
    {
      # Where (require 'bardo) finds the types, for the verbs of a context:
      # concione.lib.object pkgs { …; loadPath = [ bardo.lib.lisp ]; }
      lib.lisp = ./lisp;

      # bin/bardo: it asks the concione on the path of the types of the others, and sings them.
      packages.${system}.default = sinopia.lib.giornata pkgs {
        name = "bardo";
        loadPath = [ ./lisp ];
        script = ./bin/bardo.el;
      };

      checks.${system} = {
        # No warning is let through, and the song as tests.
        lisp = pkgs.runCommand "bardo-test-lisp"
          { nativeBuildInputs = [ (sinopia.lib.emacs pkgs) ]; } ''
          export HOME=$TMPDIR
          cp -r ${./lisp} lisp && cp -r ${./test} test && chmod -R u+w .
          emacs --batch -Q -L lisp --eval '(setq byte-compile-error-on-warn t)' \
            -f batch-byte-compile lisp/*.el
          rm -f lisp/*.elc
          emacs --batch -Q -L lisp -l test/bardo-test.el -f ert-run-tests-batch-and-exit
          touch $out
        '';
      };

      devShells.${system}.default = pkgs.mkShell { packages = [ (sinopia.lib.emacs pkgs) pkgs.gnumake ]; };

      formatter.${system} = pkgs.nixpkgs-fmt;
    };
}

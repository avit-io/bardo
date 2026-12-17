{
  description = "Bardo: verbs of technologies, for the repositories that answer concione";

  inputs.concione.url = "github:avit-io/concione";
  inputs.nixpkgs.follows = "concione/nixpkgs";

  outputs = { self, nixpkgs, concione }:
    let
      # shortcut: the checks on x86_64-linux only, like concione; genAttrs when needed.
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      bardo = import ./modules.nix;

      # The site: sito/index.org, and a page for each module written from what its code says
      # of itself, in the colours of Ocra (tools/sito.el).  It is one of the checks, and the
      # verb `pages' makes it the branch gh-pages.
      site = pkgs.runCommand "bardo-site"
        {
          nativeBuildInputs = [ pkgs.emacs-nox ];
          src = pkgs.lib.fileset.toSource {
            root = ./.;
            fileset = pkgs.lib.fileset.unions
              ([ ./sito ./tools/sito.el ] ++ map (module: module.lisp) (builtins.attrValues bardo.modules));
          };
        } ''
        export HOME=$TMPDIR
        emacs --batch -Q -L ${concione.inputs.ocra}/lisp -l ocra -f ocra-batch css > ocra.css
        emacs --batch -Q -l $src/tools/sito.el -f bardo-sito-build $out ocra.css ${toString
          (map (name: "providers/${name}") (builtins.attrNames bardo.providers)
            ++ map (name: "concepts/${name}") (builtins.attrNames bardo.concepts))}
        touch $out/.nojekyll
      '';

      # Emacs with concione, and what a module needs: no other module, and no other program.
      check = name: uses: script:
        let needs = bardo.resolve pkgs uses; in
        pkgs.runCommand "bardo-${name}"
          { nativeBuildInputs = [ (concione.lib.emacs pkgs) ] ++ needs.programs; } ''
          export HOME=$TMPDIR
          bardo() { emacs --batch -Q ${toString (map (path: "-L ${path}") needs.loadPath)} "$@"; }
          ${script}
          touch $out
        '';
    in
    {
      # bardo.lib.modules.aws: a module.  bardo.lib.resolve pkgs [ MODULE... ]: the loadPath and
      # the programs of `concione.lib.object'.
      lib = bardo;

      packages.${system} = {
        # The bard as an object of concione, with verbs of its own modules: see verbs.el.
        object = concione.lib.object pkgs
          ({ inherit self; } // bardo.resolve pkgs [ bardo.modules.nix bardo.modules.github ]);
        # nix build .#site → https://avit-io.github.io/bardo/
        inherit site;
        # Its CI and its CD: a gateway that knows the bard, and the functions of ci/.  The
        # workflow of GitHub calls it, and so does who wants to do by hand what CI does:
        # nix run .#concione -- '(check :at "main")'
        concione = concione.lib.gateway pkgs { catalog = ./ci/catalog.eld; functions = ./ci/functions.el; };
      };

      checks.${system} = {
        test = check "test" (builtins.attrValues bardo.modules)
          "BARDO_FUNCTIONS=${./ci/functions.el} bardo -l ${./test/bardo-test.el} -f ert-run-tests-batch-and-exit";
        # The bard as concione builds it: its verbs are read, and say what they are.
        object = self.packages.${system}.object;
        inherit site;
      }
      # Each module alone, with what it says it needs: it compiles with no warning, it stays in
      # the vocabulary of a verb, and every program that it runs is there.
      // pkgs.lib.mapAttrs'
        (name: module: pkgs.lib.nameValuePair "module-${name}" (check name [ module ] ''
          cp ${module.lisp}/*.el . && chmod u+w *.el
          bardo --eval '(setq byte-compile-error-on-warn t)' -f batch-byte-compile *.el
          bardo -l concione-verb -f concione-verb-check-batch *.el
          bardo -l ${./test/programs.el} -f bardo-programs-batch *.el
        ''))
        bardo.modules;

      devShells.${system}.default = pkgs.mkShell { packages = [ (concione.lib.emacs pkgs) ]; };

      formatter.${system} = pkgs.nixpkgs-fmt;
    };
}

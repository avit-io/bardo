# Bardo

Verbi di tecnologie, già scritti, per i repository che rispondono a
[Concione](https://github.com/avit-io/concione). Un repository prende quelli che gli servono e li
offre fra i suoi.

## Un esempio

Un repository entra in un registro ECR e in un cluster EKS. Lo dice nel suo script:

```elisp
(require 'bardo-aws)

(concione-verb-main
 (append shop-verbs
         (list (bardo-login bardo-ecr bardo-eks))))
```

e nel suo flake nomina il modulo, e nient'altro:

```nix
packages.x86_64-linux.object = concione.lib.object pkgs
  ({ inherit self; } // bardo.lib.resolve pkgs [ bardo.lib.modules.aws ]);
```

`login` dice in quali posti sa entrare, e rifiuta gli altri:

```
$ nix run .#object -- login to=resourceGroups/shop/providers/Microsoft.ContainerService/managedClusters/shop
login: no way into resourceGroups/shop/…: it takes an ECR registry, REGISTRY/NAME, or an EKS cluster, its ARN
```

## I moduli

| modulo  | che cosa dà                                                         | che cosa esegue |
|---------|---------------------------------------------------------------------|-----------------|
| `login` | `bardo-login`, il verbo; `bardo-way`, un modo di entrare in un posto | niente          |
| `aws`   | `bardo-ecr`, `bardo-eks`                                            | `aws`           |
| `azure` | `bardo-aks`                                                         | `az`            |

Un modulo dice in [modules.nix](modules.nix) il suo Lisp, i programmi che esegue e i moduli che usa.
`resolve` segue gli `uses` e dà a `lib.object` ciò che serve, una volta ciascuno. Un repository può
passargli anche un modulo suo: sono le stesse tre cose.

- **Un modulo dimenticato** si scopre costruendo: `Cannot open load file: … bardo-azure`.
- **Un programma dimenticato** si scopre qui: ogni modulo è provato con i soli programmi che dichiara.

## Che cosa sta qui

Ciò che si ripete in più repository, è di una tecnologia e non di chi la usa. Quali ambienti ci
sono, come si chiamano i cluster, che cosa viene dopo che cosa: quello è di chi compone.

## Le prove

`nix flake check`.

# Bardo

Il sito: [avit-io.github.io/bardo](https://avit-io.github.io/bardo/).

Verbi di tecnologie, già scritti, per i repository che rispondono a
[Concione](https://github.com/avit-io/concione). Un repository prende quelli che gli servono e li
offre fra i suoi.

## Un esempio

Un repository entra in un registro ECR e in un cluster EKS. Lo dice nel suo script:

```elisp
(require 'bardo-login-aws)

(concione-verb-main
 (append shop-verbs
         (list (bardo-login bardo-login-ecr bardo-login-eks))))
```

e nel suo flake nomina il modulo, e nient'altro:

```nix
packages.x86_64-linux.object = concione.lib.object pkgs
  ({ inherit self; } // bardo.lib.resolve pkgs [ bardo.lib.modules.login-aws ]);
```

`login` dice in quali posti sa entrare, e rifiuta gli altri:

```
$ nix run .#object -- login to=resourceGroups/shop/providers/Microsoft.ContainerService/managedClusters/shop
login: no way into resourceGroups/shop/…: it takes an ECR registry, REGISTRY/NAME, or an EKS cluster, its ARN
```

## I moduli, in due livelli

**Le tecnologie** ([providers/](providers)) valgono ciascuna da sola: funzioni che danno valori, e i
verbi che sono suoi. Non sanno dei concetti, e non richiedono altri moduli.

| modulo | che cosa dà | che cosa esegue |
|--------|-------------|-----------------|
| `aws` | `bardo-aws-ecr-password`, `bardo-aws-eks-kubeconfig` | `aws` |
| `azure` | `bardo-azure-aks-kubeconfig` | `az` |
| `github` | `bardo-github-release`, il verbo che rilascia una versione: il tag `vX.Y.Z` su un commit, e la release; `bardo-github-pages`, il verbo che pubblica un sito costruito sul ramo `gh-pages` | `gh`, `git` |
| `kubernetes` | `bardo-kubernetes-http`, ciò che un container risponde, chiesto da dentro | `kubectl` |
| `nix` | `bardo-nix-checks`, i nomi delle prove di un flake; `bardo-nix-check`, una; `bardo-nix-package`, un pacchetto costruito; `bardo-nix`, una domanda a nix | `nix` |
| `prometheus` | `bardo-prometheus-query`, una domanda; `bardo-prometheus-horizon`, il verbo che dice quanto indietro arriva. Come ci si arriva lo dice chi lo usa | niente |

**I concetti** ([concepts/](concepts)) dicono che cosa serve e che cosa si ha, e non eseguono niente.

| modulo | che cosa dà | che cosa usa |
|--------|-------------|--------------|
| `login` | `bardo-login`, il verbo che entra in un posto; `bardo-login-way`, un modo di entrarci | niente |
| `login-aws` | `bardo-login-ecr`, `bardo-login-eks` | `login`, `aws` |
| `login-azure` | `bardo-login-aks` | `login`, `azure` |
| `red` | `bardo-red-busy`, `bardo-red-failing`, `bardo-red-slow`: traffico, errori e latenza di ogni servizio | `prometheus` |
| `slo` | `bardo-slo-burn`, il budget speso | niente |

Dove va una cosa nuova? Se è di una tecnologia, nel suo modulo. Se la stessa idea vale per più
tecnologie è un concetto, e non ne nomina nessuna: ciò che lo lega a una è un modulo a parte. Per
entrare in un altro cloud si scrivono il suo provider e il suo `login-…`, qui o nel proprio
repository, e `login` non si tocca. Finché di un'idea c'è un caso solo, resta nella sua tecnologia.

## Quanto budget resta

Dove sta Prometheus è un valore, detto una volta; quali serie ci siano lo sa chi le registra. Una
promessa del 99,9% ha un budget di 0.001:

```elisp
(defconst shop-prometheus
  (bardo-kubernetes-http "monitoring" "statefulset/prometheus" "prometheus" 9090))

(let ((samples (bardo-prometheus-query shop-prometheus access "avg_over_time(checkout:errors:ratio[7d])")))
  (bardo-slo-burn (cdar samples) 0.001))
```

Con un errore dello 0,04% dà `(:burn 0.4 :left 0.6)`: speso il 40% del budget della settimana. Un campione
che non è un numero, come `NaN` dove non c'è stato traffico, manca, e il budget è `nil`: non si sa, e non
zero.

## Come si dichiara un modulo

Un modulo dice in [modules.nix](modules.nix) il suo Lisp, i programmi che esegue e i moduli che usa.
Un provider non usa altri moduli, e un concetto non esegue
programmi suoi. `resolve` segue gli `uses` e dà a `lib.object` ciò che serve, una volta ciascuno. Un repository può
passargli anche un modulo suo: sono le stesse tre cose.

- **Un modulo dimenticato** si scopre costruendo: `Cannot open load file: … bardo-azure`.
- **Un programma dimenticato** si scopre qui: ogni modulo è provato con i soli programmi che dichiara.

## Che cosa sta qui

Ciò che si ripete in più repository, è di una tecnologia e non di chi la usa. Quali ambienti ci
sono, come si chiamano i cluster, che cosa viene dopo che cosa: quello è di chi compone.

## La CI e la CD

Il bardo si controlla, si rilascia e pubblica il suo sito con Concione, come chiunque usi i suoi
moduli. È un oggetto con cinque verbi, `checks`, `check`, `site`, `pages` e `release`, presi da `nix` e
`github` ([verbs.el](verbs.el)), e ha un gateway suo, `.#concione`, che conosce solo il bardo e le
funzioni che li legano, [ci/functions.el](ci/functions.el):

```sh
nix run .#concione -- '(check :at "main")'                       # le prove a main, o a un commit
nix run .#concione -- --dry-run '(release :version "0.3.0")'     # che cosa farebbe il rilascio
nix run .#concione -- --yes '(release :version "0.3.0")'         # le prove all'ultimo main, poi il tag v0.3.0
nix run .#concione -- --dry-run '(publish)'                      # le prove all'ultimo main, e che cosa pubblicherebbe
```

Il [workflow](.github/workflows/ci.yml) non decide niente: dice quando, con quali permessi, e manda un messaggio.
`nix run` serve ad avviare Concione su una macchina che non ce l'ha:

- a ogni pull request, `check` al suo commit;
- a ogni push su `main`, `--yes '(publish)'`: le prove e poi il sito. Solo `main`, e lo dice la funzione:
  `publish` non prende un ramo, e nessuno lo sceglie;
- a mano da Actions, il messaggio che si scrive, come `(release :version "0.3.0")`: a secco, finché non si
  sceglie `--yes`.

Ciò che gira su GitHub si rifà uguale a mano.

Un altro repository fa lo stesso con le stesse righe: prende `nix` e `github` fra i suoi moduli,
offre i loro verbi col suo nome, e scrive il suo catalogo e le sue funzioni.

## Il sito

È in Org, come quello di Concione: [sito/index.org](sito/index.org), e una pagina per ogni modulo, che
[tools/sito.el](tools/sito.el) scrive da ciò che il modulo dice di sé nel codice, il commento in testa e
ciò che offre. Così non resta indietro. `nix build .#site` lo costruisce; è una delle prove, e un sito
che non si costruisce fa fallire `check`. GitHub Pages lo serve dal ramo `gh-pages`,
che va scelto una volta in Settings → Pages.

## Le prove

`nix flake check` prova l'albero che si ha davanti; `nix run .#concione -- '(check)'` prova `main` com'è su GitHub.

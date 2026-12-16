# Bardo

I value object che ogni contesto dice allo stesso modo, dichiarati una volta, e il canto degli
altri: che tipi dichiara ogni contesto, chi prende quelli del bardo, chi li cambia, e che cosa
si ripete e andrebbe detto qui.

## I tipi comuni

```elisp
(require 'bardo)
(concione-verb-main
 verbs
 (list bardo-commit bardo-ref '(environment (staging) (prod))))
```

| costante           | tipo                                                    |
|--------------------|---------------------------------------------------------|
| `bardo-commit`     | `(commit :string (= 40 (any "0-9a-f")))`                |
| `bardo-ref`        | un ramo, un tag o un commit, che non comincia con `-`   |
| `bardo-repository` | un repository di `https` o `ssh`, mai di questa macchina |
| `bardo-version`    | `1.2.3`, `1.2.3-rc.1`                                   |
| `bardo-hostname`   | il nome di un host                                      |

Sono dichiarazioni di `concione-type`, valori: un contesto le prende, non le riscrive. Con Nix,
`loadPath = [ bardo.lib.lisp ]` in `concione.lib.object`.

## Il canto

```
$ bardo --at shop=main --at billing=main --at deploy=main
(declares shop (environment (staging) (prod)))
(common shop commit)
(diverges billing ref)
(same deploy sha commit)
(again 2 ((staging) (prod)) (shop environment) (deploy env))
(taken commit 1 shop)
```

| riga                          | che cosa dice                                                    |
|-------------------------------|------------------------------------------------------------------|
| `(declares CONTESTO TIPO)`    | il contesto dichiara il tipo                                     |
| `(common CONTESTO NOME)`      | usa il tipo del bardo                                            |
| `(diverges CONTESTO NOME)`    | il nome è del bardo, il tipo no                                  |
| `(same CONTESTO NOME BARDO)`  | il tipo è del bardo, sotto un altro nome                         |
| `(again N CORPO (CONTESTO NOME)…)` | lo stesso tipo in N contesti, e non nel bardo: da dire qui  |
| `(taken NOME N CONTESTO…)`    | quanti contesti prendono il tipo del bardo                       |

Il bardo chiede a Concione, `(catalog)` e `(verbs OGGETTO :at RAMO)`, e a nessun altro; legge e
basta. Il ramo lo dice chi chiama, con `--at OGGETTO=RAMO`, una volta per oggetto: un oggetto
senza ramo non si chiede, e il bardo lo dice sull'errore standard.
`--concione CMD` dice quale Concione.

## Le prove

`nix flake check`, o `make test` con Sinopia clonato accanto.

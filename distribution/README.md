# Konig IDE Distribution (MVP Windows)

Este diretorio contem o bootstrap da instalacao por comando para a Konig IDE.

## Estado atual

1. `install.ps1`: script principal de instalacao.
2. `manifest-beta.json`: manifesto beta com artefato e hash.
3. Validacao SHA256 obrigatoria antes da instalacao.

## Teste local imediato

No PowerShell, execute:

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
.\\distribution\\install.ps1 -ManifestPath .\\distribution\\manifest-beta.json
```

Para apenas validar download e hash sem instalar:

```powershell
.\\distribution\\install.ps1 -ManifestPath .\\distribution\\manifest-beta.json -NoInstall
```

## Endpoint de producao planejado

Comando oficial definido:

```powershell
irm https://get.konigbr.tech/ide | iex
```

Para isso, hospedar `install.ps1` em `https://get.konigbr.tech/ide` e expor um manifesto em:

`https://get.konigbr.tech/ide/manifest-beta.json`

## Observacao importante

Neste bootstrap inicial, o manifesto usa VSCodium como base binaria para validar a esteira de instalacao por comando.
No proximo passo da v0.1 beta, o manifesto deve apontar para os artefatos publicados no GitHub Releases da propria Konig IDE.

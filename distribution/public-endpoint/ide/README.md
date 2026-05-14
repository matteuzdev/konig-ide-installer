# Endpoint `get.konigbr.tech/ide`

Este diretorio representa exatamente o que deve estar publicado no endpoint:

- `https://get.konigbr.tech/ide` -> `install.ps1`
- `https://get.konigbr.tech/ide/manifest-beta.json` -> manifesto beta

## Arquivos obrigatorios

1. `install.ps1`
2. `manifest-beta.json`

## Comando oficial

```powershell
irm https://get.konigbr.tech/ide | iex
```

## Publicacao rapida (sem CI)

1. Copie os dois arquivos para o host que responde `get.konigbr.tech`.
2. Configure o servidor para devolver `install.ps1` quando a rota for `/ide`.
3. Garanta HTTPS ativo.

## Validacao

```powershell
Invoke-WebRequest https://get.konigbr.tech/ide -UseBasicParsing | Select-Object -ExpandProperty StatusCode
Invoke-RestMethod https://get.konigbr.tech/ide/manifest-beta.json
```


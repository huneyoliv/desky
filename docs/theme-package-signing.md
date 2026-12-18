# Pacotes `.dky` assinados

## Objetivo e limite de segurança

O Desky assina cada pacote exportado com uma identidade **Ed25519 da instalação do autor**. Não existe uma chave privada universal embutida no aplicativo: ela poderia ser extraída e usada para assinar pacotes maliciosos.

A assinatura oferece integridade e autenticidade da identidade signatária. Ela **não declara que o conteúdo é seguro**: limites de ZIP, paths, hashes, tipos de asset e validação do `ThemeSpec` continuam obrigatórios.

## Confiança e compartilhamento

- A chave privada fica no armazenamento seguro da plataforma e nunca entra no `.dky`.
- A própria chave pública é confiável automaticamente.
- Um pacote sem assinatura, com assinatura inválida ou com qualquer payload alterado é rejeitado.
- Um pacote validamente assinado por uma identidade desconhecida não é instalado. O usuário precisa confirmar o fingerprint SHA-256 completo do signatário; só então a chave pública é adicionada à trust store local e a importação pode ser repetida.
- Ao receber um tema de um amigo, o fingerprint deve ser conferido por um canal independente quando a proveniência importar. Aceitar qualquer fingerprint sem conferir equivale a confiar em qualquer signatário.
- Temas v1/v2 já instalados continuam legíveis localmente e podem ser reexportados como pacotes assinados. A importação pública de pacotes antigos sem assinatura é rejeitada.

## Formato de pacote v3

O pacote ZIP contém `manifest.json`, `theme.json`, `signature.json`, zero ou mais arquivos sob `assets/` e, opcionalmente, `preview.png`. Diretórios, links, paths inseguros, duplicatas case-insensitive e entradas não declaradas são proibidos.

### `manifest.json`

```json
{
  "format": "desky.theme",
  "schemaVersion": 3,
  "id": "uuid",
  "name": "Tema",
  "author": "Autor",
  "description": "",
  "version": 1,
  "theme": {
    "path": "theme.json",
    "size": 1234,
    "sha256": "64 hex chars"
  },
  "assets": [
    {
      "path": "assets/images/wall.png",
      "size": 1234,
      "sha256": "64 hex chars"
    }
  ],
  "preview": {
    "path": "preview.png",
    "size": 1234,
    "sha256": "64 hex chars"
  }
}
```

`preview` é opcional. Os metadados devem ser idênticos aos do `ThemeSpec`. Cada entrada de payload precisa ser declarada e ter tamanho e SHA-256 verificados; cada asset declarado precisa ser referenciado pelo spec, e toda referência do spec precisa estar declarada. A única exceção é `preview.png`, que precisa ter assinatura PNG válida.

### `signature.json`

```json
{
  "format": "desky.theme.signature",
  "schemaVersion": 1,
  "algorithm": "Ed25519",
  "keyId": "SHA-256 da chave pública, em hex",
  "publicKey": "32 bytes, base64",
  "signature": "64 bytes, base64"
}
```

A mensagem assinada é a concatenação de:

1. os bytes UTF-8 de `desky.theme/v3` seguidos por um byte zero;
2. os bytes **exatos** de `manifest.json` armazenados no pacote.

Assinaturas não são calculadas sobre a serialização ZIP, evitando diferenças de timestamps e compressão. O manifest cobre o conteúdo de `theme.json`, todos os assets e a prévia por SHA-256.

`keyId` precisa ser o SHA-256 dos 32 bytes de `publicKey`. A verificação criptográfica ocorre antes de qualquer decisão de confiança; uma assinatura inválida nunca abre o diálogo de novo signatário.

## Limites

- Pacote comprimido: 80 MiB.
- Total descomprimido: 75 MiB.
- Entradas: 20 (suficiente para os oito papéis tipográficos, wallpapers por tela e metadados).
- `manifest.json`: 64 KiB; `theme.json`: 256 KiB; `signature.json`: 16 KiB.
- Imagens/fontes: 20 MiB por asset; vídeos: 50 MiB; demais assets: 50 MiB, sujeitos também ao total.
- Tamanhos declarados no ZIP são verificados antes da leitura; tamanhos e hashes reais são verificados novamente depois da leitura.

## Ciclo de vida da chave

A identidade é criada sob demanda na primeira exportação. Perder o armazenamento seguro impede assinar novamente com a identidade anterior, mas não revela a chave privada nem permite falsificar assinaturas antigas. Pacotes antigos ainda podem ser importados confirmando sua chave pública válida como um novo signatário. Backup/portabilidade da identidade privada fica fora deste corte e deve usar um formato criptografado separado, nunca o `.dky` comum.

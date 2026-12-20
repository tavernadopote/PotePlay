# PotePlay — assinatura Android consistente (sem conflito ao atualizar)

## Por que deu conflito

Até a 0.1.1 os APKs do GitHub Actions assinavam com a **chave debug**.
Cada máquina do Actions gera a sua, então um APK novo pode ter
assinatura diferente do instalado. O Android então recusa atualizar
por cima e obriga desinstalar. Não é o número da versão sozinho:
atualizar por cima exige **mesmo applicationId + mesma assinatura +
versionCode maior**.

A correção preparada: Gradle e workflow leem um keystore próprio dos
secrets do GitHub. Com os secrets configurados, todo APK de push e de
tag usa a mesma chave. Em tag `v*`, se faltar secret, o build **falha**
em vez de publicar APK debug.

> Transição inevitável: o primeiro APK assinado com a chave nova ainda
> conflita com o debug instalado hoje — desinstalar uma última vez no
> celular e na TV, instalar o assinado, e daí em diante atualizar por
> cima. Perder o keystore/senhas depois = repetir esse problema pra
> todo mundo. Guarde backup fora do GitHub e fora do chat.

## 1. Criar o keystore (no seu PC, uma vez só)

Precisa do Java (`keytool` vem com o JDK). Escolha senhas fortes e
guarde num gerenciador de senhas. **Nunca mande as senhas no chat.**

Linux:

```bash
mkdir -p ~/poteplay-assinatura
keytool -genkeypair -v \
  -keystore ~/poteplay-assinatura/poteplay-release.jks \
  -alias poteplay \
  -keyalg RSA -keysize 4096 -validity 10000
```

Windows (PowerShell, ajuste a pasta):

```powershell
mkdir $HOME\poteplay-assinatura
keytool -genkeypair -v `
  -keystore $HOME\poteplay-assinatura\poteplay-release.jks `
  -alias poteplay `
  -keyalg RSA -keysize 4096 -validity 10000
```

Ele pede: senha do keystore, nome/organização (pode ser
`Taverna do Pote` / `Parnamirim` / `BR`) e senha da chave — pode usar
a mesma do keystore pra simplificar, desde que guardada.

Backup: copie `poteplay-release.jks` pra um segundo lugar seguro
(pendrive/nuvem privada) junto das senhas no gerenciador. O arquivo
sozinho sem senha não serve; a senha sem arquivo também não.

## 2. Transformar o keystore em texto (base64) pro secret

Linux:

```bash
base64 -w0 ~/poteplay-assinatura/poteplay-release.jks > ~/poteplay-assinatura/keystore-base64.txt
```

Windows (PowerShell):

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("$HOME\poteplay-assinatura\poteplay-release.jks")) |
  Set-Content -NoNewline $HOME\poteplay-assinatura\keystore-base64.txt
```

Esse texto é segredo igual ao arquivo: só vai pro secret do GitHub,
nunca pro repositório nem pro chat.

## 3. Criar os 4 secrets no GitHub

Abra direto:
https://github.com/tavernadopote/PotePlay/settings/secrets/actions

**New repository secret**, um por vez:

| Nome exato | Valor |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | conteúdo inteiro de `keystore-base64.txt` |
| `ANDROID_KEYSTORE_PASSWORD` | senha do keystore |
| `ANDROID_KEY_ALIAS` | `poteplay` |
| `ANDROID_KEY_PASSWORD` | senha da chave |

## 4. Subir o workflow atualizado e rerodar

O arquivo `.github/workflows/build.yml` atualizado precisa estar no
repo (o Graven entrega a cópia; workflow é o arquivo que você sobe).
Depois: aba **Actions → Build PotePlay → Run workflow** (ou qualquer
push novo). No job APK, confira:

- passo “Preparar assinatura release” dizendo
  `Assinatura release configurada.`;
- passo “Conferir assinatura dos APKs” mostrando o mesmo
  `SHA-256 digest` nos 3 APKs. Esse resumo é público e pode comparar
  entre builds: tem que ser **sempre igual** daqui pra frente.

Baixe os artifacts, desinstale o PotePlay debug do celular e da TV
**uma última vez**, instale `arm64-v8a` no celular e `armeabi-v7a`
na TV. A próxima versão já instala por cima e o verificador de
atualização do app passa a fazer sentido.

## Versionamento (versionCode sempre crescente)

`pubspec.yaml` agora é `0.1.1+1010`. Esquema:
`((major*100+minor)*100+patch)*10 + revisão`.

| Versão | pubspec | Observação |
|---|---|---|
| 0.1.1 assinada | `0.1.1+1010` | primeira com chave própria |
| 0.1.2-instavel | `0.1.2+1020` | pre-release `-instavel` |
| 0.1.2 estável | `0.1.2+1021` | maior que a instável dela |
| 0.1.3-instavel | `0.1.3+1030` | |
| 0.2.0 estável | `0.2.0+2001` | |

Regras: nunca reutilizar nem diminuir o `+número`; correção da mesma
versão sobe a revisão (`+1022`, `+1023`...); a tag do GitHub tem que
bater com a versão interna (`v0.1.1` ↔ `0.1.1+1010`). O verificador
compara a tag com `appVersion` e baixa o APK da ABI real do aparelho
(TV `armeabi-v7a`, celular `arm64-v8a`); sem asset da ABI certa, ele
não entrega APK errado.

## Build local assinado (opcional)

Crie `app/android/key.properties` (já está no `.gitignore`, nunca
commitar):

```properties
storeFile=/caminho/absoluto/poteplay-release.jks
storePassword=<senha do keystore>
keyAlias=poteplay
keyPassword=<senha da chave>
requireReleaseSigning=true
```

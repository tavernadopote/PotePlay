# Beta 0.1.0 — passo exato do Leandro (uma vez só)

A integração não tem permissão pra subir workflow, então este
passo é seu, uma única vez:

1. Abra o repositório `tavernadopote/PotePlay` no GitHub.
2. Botão **Add file → Create new file**.
3. No nome, digite exatamente: `.github/workflows/build.yml`
   (o GitHub cria as pastas sozinho ao digitar as barras).
4. Cole o conteúdo do arquivo `.github/workflows/build.yml`
   deste repositório local (o Graven te manda o texto).
5. **Commit changes** direto na `main`.
6. Aba **Actions**: o build roda sozinho e gera APKs
   (celular arm64 + TV armeabi-v7a), AppImage e ZIP do
   Windows como artifacts do run.
7. Pra publicar a release 0.1.0: aba **Releases → Draft a
   new release**, tag `v0.1.0`, publicar. A tag dispara o
   workflow e a release recebe os executáveis sozinha.

Aviso honesto: APK hoje assina com chave debug (serve pra
instalar/testar; antes de distribuir pra valer, criar
keystore próprio como secret — trocar de chave depois força
desinstalar/reinstalar).

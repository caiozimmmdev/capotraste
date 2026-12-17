# Capotraste

App pessoal de cifras de violão (Flutter/Dart, Android).

## Como sai uma versão nova
1. Suba `version:` no `pubspec.yaml` (ex.: `1.9.7+17`, o número depois do `+` sempre maior) e `appVersion` + `appBuild` em `lib/state.dart`.
2. Escreva as novidades em `NOVIDADES.txt`.
3. Crie a tag `v1.9.6` (ou clique em **Actions > Publicar versão > Run workflow**).

A automação compila o APK, gera o `version.json` e cria a Release. O app vê a versão nova sozinho.

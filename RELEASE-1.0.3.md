# KT WIRZADE 1.0.3

Atualização gratuita de segurança e confiabilidade para Windows 10/11 x64. Mantém o fluxo de APBX, a interface, as configurações e o histórico existente de rollback. A abertura do aplicativo não aplica playbooks automaticamente.

## O que mudou

- **Dependências atualizadas:** System.Text.Json e componentes .NET 10 na versão 10.0.16; bibliotecas 7-Zip x64 na versão 26.06.
- **Cache do aplicativo:** o WIRZADE confere as cópias incorporadas antes de carregar dependências ou iniciar o CLI. Uma cópia antiga e bloqueada não é reutilizada.
- **Atualizador:** quando é preciso usar o `SHA256SUMS.txt`, entradas duplicadas ou malformadas para o arquivo não são aceitas.
- **Empacotamento:** versão da interface, CLI e motor conferida; o manifesto registra o commit de origem e o SHA-256 do executável.

## Como atualizar

1. Aguarde o fim de qualquer playbook em execução e feche todas as instâncias do KT WIRZADE.
2. Use o painel **Atualizações** ou [baixe o executável oficial para Windows x64](https://github.com/KT-TWEAKS/KT-WIRZADE/releases/download/v1.0.3/KT-WIRZADE-v1.0.3-win-x64.exe). Nas versões que não conseguem consultar o GitHub, use o download manual.
3. Confira o SHA-256 com o `SHA256SUMS.txt` da release antes de abrir o executável. A conferência de integridade não substitui assinatura Authenticode.
4. Requer .NET Framework 4.8. Faça backup antes de aplicar playbooks; o rollback não cobre todas as alterações.

## Validação

A distribuição passa por build Windows, testes de cache e checksums com dados sintéticos e extração de um arquivo de texto com as bibliotecas 7-Zip empacotadas. O pacote também é conferido depois da transferência entre runners. Essa validação não executa playbooks nem substitui testes de interface em um Windows real.

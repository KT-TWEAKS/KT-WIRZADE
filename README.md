<div align="center">

<img src="assets/banner.png" alt="Banner oficial da KT TWEAKS" width="100%">

<h1>KT WIRZADE</h1>

<p><strong>Playbooks para configurar, personalizar e otimizar o Windows 10/11.</strong></p>

<p><a href="https://github.com/KT-TWEAKS/KT-WIRZADE/releases/latest">Download</a> · <a href="https://kt-wirzade-site.vercel.app/docs">Documentação</a> · <a href="https://kt-tweaks-apbx.vercel.app/">Catálogo APBX</a> · <a href="https://github.com/KT-TWEAKS/KT-WIRZADE/issues">Reportar problema</a></p>

</div>

## Visão geral

O KT WIRZADE carrega pacotes `.apbx`, apresenta as opções do playbook e executa as ações escolhidas. A interface gráfica e a CLI compartilham o motor de execução. O projeto é uma versão customizada e expandida do [AME Wizard](https://ameliorated.io).

| Área | Recursos |
| :-- | :-- |
| Execução | Interface guiada, CLI e etapas com privilégios de Administrator ou TrustedInstaller |
| Criação | DevKit para editar, validar e empacotar playbooks |
| Recuperação | Histórico por sessão e rollback para operações com backup ou suporte à reversão |
| Distribuição | Releases oficiais e verificação de integridade por SHA-256 |

## Começar

1. Baixe a [release mais recente](https://github.com/KT-TWEAKS/KT-WIRZADE/releases/latest) para Windows 10/11 x64.
2. Consulte o [guia de instalação de playbooks](https://kt-wirzade-site.vercel.app/docs/instalar-playbooks) e escolha um pacote do [catálogo](https://kt-tweaks-apbx.vercel.app/).
3. Revise as tarefas, os requisitos e as opções antes da execução.

O rollback tem limites: aplicativos removidos, comandos arbitrários e ações sem backup podem exigir recuperação manual. Mantenha um backup do sistema antes de aplicar mudanças importantes. [Entenda o rollback](https://kt-wirzade-site.vercel.app/docs/rollback) e a [segurança do motor](https://kt-wirzade-site.vercel.app/docs/seguranca).

## Desenvolver

O código está organizado em `KTWirzade.GUI` (WPF), `KTWirzade.Shared` (motor), `KTWirzade.CLI`, `Core` e `Interprocess`. O build oficial requer Windows, MSBuild e os Developer Packs do .NET Framework 4.7.2 e 4.8.

```powershell
.\scripts\build-release.ps1
```

Para criar pacotes, use o [APBX Developer](https://kt-wirzade-site.vercel.app/docs/apbx-developer). Consulte também o [changelog](CHANGELOG.md) e a [documentação pública](https://kt-wirzade-site.vercel.app/docs).

## Licença

[MIT](LICENSE) · Um projeto da [KT TWEAKS](https://github.com/KT-TWEAKS).

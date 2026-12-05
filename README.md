# 🦈 OceanCleaners

Um jogo educativo no estilo *survivor* (inspirado em Vampire Survivors), onde você controla um tubarão que enfrenta ondas de poluição para limpar o oceano. O projeto está alinhado ao **ODS 14 — Vida na Água**, buscando conscientizar sobre o impacto do descarte incorreto de resíduos nos ecossistemas marinhos, através de uma experiência interativa e divertida.

> Projeto desenvolvido como parte de uma atividade de extensão universitária, conectando conhecimento acadêmico, tecnologia e sustentabilidade.

🔗 **[Jogar no navegador](https://oceancleaners.netlify.app)** — versão final

---

## 🎮 Sobre o jogo

Escolha a build do seu tubarão herói e enfrente hordas de lixo — latas, caixinhas de suco e elites — em um mapa amplo do fundo do mar. Derrote inimigos para ganhar XP, suba de nível, desbloqueie novos ataques e monte sua build. Depois de abates suficientes, um portal se abre na torre e leva até o chefe final: o **Rei Petróleo**, uma mancha de petróleo viva que se transforma em fábrica no meio da luta. A cada vitória ele volta mais forte, e o ciclo recomeça.

---

## ✨ Funcionalidades

### Builds do tubarão
Escolhidas no menu inicial, definem o ataque principal e quais ataques podem ser desbloqueados:
- 🗡️ **Espadachim** (corpo a corpo) — espada e escudo; o corte sai da espada e se estende como uma lâmina de água
- 🫧 **Bolhudo** (à distância) — varinha de coral que dispara bolhas, com upgrade que abre o tiro em leque
- Limite de **3 ataques** por build (1 principal + 2 escolhidos); ataques que não combinam com a build não aparecem

### Ataques
- **Corte** — golpe em cone saindo da espada
- **Bolhas** — projéteis à distância
- **Pulso (redemoinho)** — onda em área ao redor do tubarão
- **Ouriço** — ouriços orbitando o tubarão
- **Água-viva** — zona elétrica com dano contínuo e lentidão
- **Lula** — nuvem de tinta com dano contínuo e cegueira (o inimigo perde o rumo)

### Inimigos
- 🥫 **Lata** — persegue e ataca corpo a corpo
- 🧃 **Caixinha de suco** — atira de longe
- 💪 **Elite** — grandalhão que pula em cima do jogador e gera uma onda de impacto (no máximo 2 ao mesmo tempo)
- Sistema de *pool* de inimigos (reaproveitamento de objetos, otimizando performance) e ritmo de spawn que acelera com o nível

### 👑 Chefe final: Rei Petróleo
- Portal aberto na porta da torre após 200 abates, com uma **flecha indicando onde ele está**
- Tela de apresentação do chefe e barra de vida no topo da tela
- **Forma 1 — Gosma:** mãos de petróleo (esmagar, peteleco, agarrar, tapa) e um **pulo em cima do jogador** que deixa uma poça grudenta
- **Forma 2 — Fábrica (a partir de 50% de vida):** fica no topo da arena e ataca o mapa inteiro — jato de petróleo pela boca, varredura, chuva, meteoros, colunas, espiral e o ultra-ataque **Erupção de Petróleo** (inunda a arena; só as bolhas de água limpa protegem)
- **Expressões** da fábrica: os olhos seguem o jogador, ela debocha quando acerta e grita no ultra
- Quanto menos vida, **mais rápido e mais agressivo** (golpes emendados em combo)
- Câmera da luta que afasta o zoom para manter o chefe sempre visível
- **Loop infinito:** a cada vitória o chefe volta mais forte, rápido e resistente

### Progressão (XP e Level Up)
- Cada inimigo derrotado concede XP; o XP necessário cresce geometricamente: `xp_necessario = 30 × 1.3^(nível - 1)`
- A cada nível, o jogo pausa e oferece melhorias: ❤️ Vida, ⚔️ Dano, 🏃 Velocidade, ⚡ Cadência, 🧛 Rouba Vida e 🦔 Ouriço
- A cada 50 abates: **novo ataque** (ou upgrade do principal quando a build está completa)
- A cada 30 abates: **alcance ampliado** de um ataque
- Os upgrades valem apenas durante a partida atual

### Interface (HUD)
- Barra de vida, barra de XP e nível atual
- Cronômetro de sobrevivência e contador de inimigos derrotados
- Avisos na tela (portal aberto, novos ataques etc.)
- Controles maiores e câmera mais próxima no celular

### Áudio
- Música de menu e de gameplay contínuas (Autoload, não reiniciam ao trocar de cena)
- **Música do chefe** própria (rock pesado de guitarra), com versão mais intensa na forma de fábrica
- Efeitos sonoros para ataques, inimigos, chefe, interface e game over

### Menus e fluxo
- Tela inicial com escolha de build
- Tela de Game Over com tempo sobrevivido e inimigos derrotados, com opções de tentar novamente ou voltar ao menu

---

## 🛠️ Tecnologias

- **Motor:** [Godot Engine 4.6.2](https://godotengine.org/)
- **Linguagem:** GDScript
- **Arte:** Tiny Swords (asset pack) + arte customizada
- **Áudio:** trilhas royalty-free (Pixabay) + música do chefe e efeitos sonoros sintetizados em Python
- **Hospedagem:** versão web exportada pelo Godot e publicada no [Netlify](https://www.netlify.com/)

---

## 📁 Estrutura do projeto

```
Oceancleaner/
├── assets/
│   ├── audio/             # Música do chefe e efeitos sonoros
│   ├── boss/              # Quadros de animação do Rei Petróleo
│   ├── sfx/               # Trilhas de menu e gameplay
│   ├── ui/                # Elementos de interface
│   ├── tiny_swords/       # Asset pack de arte (inclui o mapa principal)
│   └── _originais/        # Fontes e geradores (scripts Python de áudio, sprites e mapa)
├── scenes/
│   ├── ui/                # Telas (menu, HUD, game over, painel de upgrade)
│   ├── maps/              # Mapa principal
│   ├── arena_boss.gd      # Arena do chefe
│   ├── portal_boss.gd     # Portal para a arena
│   ├── gerenciador_inimigos.gd
│   ├── player.tscn
│   └── inimigo*.tscn
├── scripts/
│   ├── abilities/         # Ataques do tubarão
│   ├── boss/              # Rei Petróleo, efeitos, câmera da luta, intro e barra de vida
│   ├── ui/                # Flecha do portal
│   ├── player.gd
│   ├── inimigo*.gd
│   ├── sons.gd            # Autoload de efeitos sonoros
│   └── musica_fundo.gd    # Autoload de música global
└── project.godot
```

---

## 🚀 Como rodar localmente

1. Instale o [Godot Engine 4.6.2](https://godotengine.org/download)
2. Clone este repositório:
   ```bash
   git clone https://github.com/Natan121206/Oceancleaner.git
   ```
3. Abra o projeto pelo Godot (`project.godot`)

### ⚠️ Ajuste necessário na câmera (primeira execução)

Ao rodar o projeto pela primeira vez no editor, a câmera pode não seguir o jogador corretamente. Para corrigir:

1. No ícone de câmera na parte superior do nó do player, habilite a opção **"Manipular câmera do jogo diretamente"**
2. Em seguida, nas **opções de integração**, desative a caixa **"Interagir jogo na próxima execução"**
3. Feche a janela do jogo e execute novamente

---

## 📅 Histórico de versões

| Versão | Destaques |
|---|---|
| 0.1 / 0.2 | Versões iniciais (base de movimentação, combate e mapa) |
| 0.3 | Sistema de XP e níveis — jogador ganha XP ao derrotar inimigos e sobe de nível |
| 0.4 | Painel de upgrades ao subir de nível (vida, dano, velocidade), com botões reativos (hover/pressed) |
| 0.5 | Novos inimigos (caixinha de suco e elite), mapa com colisões e limpeza de assets |
| **1.0** | **Versão final:** builds do tubarão, novos ataques (bolhas, água-viva, lula, ouriço), chefe Rei Petróleo com duas formas, arena, portal com indicador, música e efeitos sonoros próprios, mapa ampliado |

---

## ✅ Roadmap

- [x] Novas variações de inimigos
- [x] Diferentes tipos de ataque para o jogador
- [x] Novas opções de upgrade voltadas para os ataques
- [x] Mapa funcional com colisões
- [x] Chefe final

---

## 👥 Equipe

- Arthur Kauan
- Eduardo Apolonio
- Guilherme Araujo
- Henrique Santiago
- Natan Yuji

---

## 🎵 Créditos de áudio

- Trilhas de menu e gameplay obtidas via [Pixabay](https://pixabay.com/music/), sob a *Pixabay Content License* (uso livre, incluindo comercial, sem exigência de atribuição).
- Música do chefe e efeitos sonoros criados para o projeto, sintetizados em Python (scripts em `assets/_originais/audio/`).

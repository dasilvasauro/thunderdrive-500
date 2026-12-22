# THUNDERDRIVE 500

Jogo de corrida arcade 3D low-poly para Android (Godot 4.3), inspirado em **Daytona USA** da Sega, com interface 16-bit urgente, música Rock original e resposta física via sensores e vibração.

## Destaques
- **Fluxo clássico Daytona**: Tela Título → Seleção de Modo → Seleção de Pista → Seleção de Carro & Livery (showroom 3D giratório) → Seleção de Câmbio (**Automático** vs **Manual 4 marchas**) → **Rolling Start**!
- **Sensação física no celular**:
  - Direção por **sensor de inclinação (Tilt)** com calibração ou **Touch**
  - **Vibração tátil (Haptics)** dedicada para freios, troca de marcha, zebra (rumble strip), drift, off-road, slipstream, pit stop e colisões
  - Sensação intensa de velocidade com FOV dinâmico, speed lines radiais, slipstream e 3 câmeras (`CHASE`, `FAR`, `BUMPER`)
- **4 pistas 3D detalhadas** com cenários grandiosos, pontes de patrocínio 3D, arquibancadas com plateia animada, flashes de câmera, torres de luz, dirigível, fogos de artifício e **via dedicada de Pit Stop com equipe 3D animada**:
  1. **Suncoast Speedway** (Tri-Oval diurno com banking de 24°)
  2. **Red Rock Canyon** (Circuito misto com relevo e escultura gigante na montanha)
  3. **Neon Metro GP** (Circuito urbano noturno com arranha-céus e holofotes)
  4. **Thunderdome 500** (Super-oval ao entardecer com banking de 28° e fogos)
- **4 modelos 3D de carros** (`Stallion GT`, `Viper X`, `Bruiser 427`, `Phantom RS`) com **liveries únicas sem repetição** no grid inteiro.
- **6 Rivais nomeados** (estilo OutRun) com IA mais agressiva, bloqueio, vácuo e balões de provocação com retrato pixel art.
- **3 Modos de Jogo**:
  - **Arcade**: 20 carros, 4–8 voltas, cronômetro regressivo com checkpoints (`TIME EXTENDED!`)
  - **Endurance 100**: 100 voltas, **32 carros**, desgaste de pneus e combustível (pit stop estratégico!)
  - **Elimination**: 16 carros, 15 voltas — o último colocado é eliminado a cada volta!
- **Configurações**: Scanlines CRT (`OFF / LIGHT / HEAVY`), Dificuldade (`EASY / NORMAL / HARD / INSANE`), Direção, Vibração, Qualidade 3D, Unidades (`KM/H / MPH`), Volumes.
- **Trilha sonora Rock + Locutor Arcade** 100% gerados proceduralmente.

## Compilação do APK (GitHub Actions)
Cada push na branch `main` dispara automaticamente o workflow [Build Android APK](.github/workflows/android-build.yml) e disponibiliza o `ThunderDrive500.apk` na aba **Actions → Artifacts**.
Para gerar uma Release automática, basta criar uma tag `v1.0.0`.

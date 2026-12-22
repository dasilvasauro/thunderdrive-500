# ARIZONA 500

Jogo de corrida arcade 3D low-poly para Android (Godot 4.3), inspirado em **Daytona USA** da Sega, com visual retrô 16-bit de botões físicos chanfrados, tipografia cromada com gradiente animado, música Rock original e resposta física via sensores e vibração.

## Destaques
- **Fluxo clássico Daytona com seleção por inclinação**: Tela Título → Seleção de Modo → Seleção de Pista → Seleção de Carro & Livery (showroom 3D com os 4 carros lado a lado!) → Seleção de Câmbio (**Automático** vs **Manual 4 marchas**) → **Rolling Start**!
- **Sensação física no celular**:
  - Direção primária por **sensor de inclinação (Tilt)** com calibração e pedais metálicos reais de **GAS** e **BRAKE** (com opção **Touch** nas configurações)
  - Navegação horizontal nos menus inclinando o celular como um volante e confirmando no pedal de acelerador
  - **Vibração tátil (Haptics)** dedicada para freios, troca de marcha, zebra, drift, off-road, slipstream, pit stop e colisões
  - Sensação intensa de velocidade com câmera próxima estilo Daytona, FOV dinâmico, speed lines radiais e 4 câmeras (`CLOSE ARCADE`, `MID CHASE`, `FAR CHASE`, `BUMPER`)
- **4 pistas 3D detalhadas** com pontes de patrocínio 3D, arquibancadas com plateia animada, flashes de câmera, torres de luz, dirigível, fogos de artifício e **via dedicada de Pit Stop rápido**:
  1. **Suncoast Speedway** (Tri-Oval diurno com banking de 24°)
  2. **Red Rock Canyon** (Circuito misto com relevo e escultura gigante na montanha)
  3. **Neon Metro GP** (Circuito urbano noturno com arranha-céus e holofotes)
  4. **Arizona 500 Dome** (Super-oval ao entardecer com banking de 28° e fogos)
- **Geometria exata stock car Daytona** compartilhada por todos os carros, com shader de pintura metálica NASCAR, janelas com tela de proteção e barras verticais, patrocinadores, pneus slick com letreiro amarelo e **liveries únicas sem repetição** (rivais com pinturas de destaque).
- **6 Rivais nomeados** (estilo OutRun) com IA mais agressiva, bloqueio, vácuo e balões de provocação com retrato pixel art.
- **3 Modos de Jogo**: **Arcade**, **Endurance 100** (100 voltas, 32 carros) e **Elimination** (16 carros, 1 eliminado por volta).
- **Configurações**: Scanlines CRT, Dificuldade, Direção, Sensibilidade/Inversão do Tilt, Vibração, Qualidade 3D, Unidades (`KM/H / MPH`), Volumes.
- **Trilha sonora Rock + Locutor Arcade** 100% gerados proceduralmente.

## Compilação do APK (GitHub Actions)
Cada push na branch `main` dispara automaticamente o workflow [Build Android APK](.github/workflows/android-build.yml) e disponibiliza o `Arizona500.apk` na aba **Actions → Artifacts**.
Para gerar uma Release automática, basta criar uma tag `v2.0.0`.

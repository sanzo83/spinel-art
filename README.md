# spinel-art

A zero-dependency Ruby CLI for terminal visual art & compute benchmarks, designed to run identically on **CRuby** and as a standalone native binary compiled with **[Spinel](https://github.com/matz/spinel)** (Ruby AOT compiler).

同じ 1 ファイルの Ruby コード（`spinel_art.rb`）を、そのまま **CRuby** でも **Spinel 製ネイティブバイナリ** でも動かして、ターミナル描画と処理速度の差を体感できる実験用 CLI ツールです。

---

## Real-Time Comparison: CRuby vs Spinel

Both recordings below run the **exact same `spinel_art.rb`** side-by-side on the same real-time timeline (Apple Silicon macOS, CRuby 3.2.11 vs Spinel native binary).

### Mandelbrot Fractal Zoom (40 frames — **40.9x faster**)
![CRuby vs Spinel Mandelbrot Zoom](assets/vs_mandelbrot.gif)

### 3D Spinning Donut (200 frames — **19.2x faster**)
![CRuby vs Spinel 3D Donut](assets/vs_donut.gif)

### Conway's Game of Life — Gosper Glider Gun
![Spinel Game of Life](assets/life_gun.gif)

---

## Pure Compute Benchmark

Sample output of `./compare.sh` on Apple Silicon (macOS) with identical checksums across CRuby and Spinel:

| Benchmark | CRuby 3.2.11 | Spinel Native | Speedup |
| :--- | ---: | ---: | ---: |
| Mandelbrot (`400×200`, `iter=500`) | 745.95 ms | **17.96 ms** | **41.5x** |
| Game of Life (`160×80`, `400 gens`) | 842.56 ms | **19.81 ms** | **42.5x** |
| 3D Donut (`80×40`, `120 frames`) | 914.44 ms | **49.28 ms** | **18.6x** |
| **TOTAL** | **2,502.95 ms** | **87.05 ms** | **28.8x** |

---

## Features

- **Single-file, zero dependencies**: Plain Ruby with deterministic PRNG so CRuby and Spinel produce byte-for-byte identical computation checksums.
- **256-color ANSI half-block rendering** (`▀` / `▄` / `█`) for doubled vertical resolution, plus `--ascii` fallback mode.
- **4 commands**:
  - `mandelbrot` — Static fractal or real-time Seahorse Valley zoom (`--animate`)
  - `life` — Conway's Game of Life (`--preset gun | random | pulsar`)
  - `donut` — 3D shaded spinning torus
  - `bench` — Pure-compute benchmark with checksum verification

---

## Getting Started

### Prerequisites

- [Spinel](https://github.com/matz/spinel) built from source (on `PATH`, or pass `SPINEL=/path/to/spinel`)
- Ruby (optional, for comparing against CRuby)

### Build

```bash
# If `spinel` is on your PATH (or located at ../spinel/bin/spinel):
make

# Or specify the compiler path explicitly:
make SPINEL=/path/to/spinel
```

### Usage

```bash
# Show help
./spinel-art help

# 1. Mandelbrot fractal (static / real-time zoom)
./spinel-art mandelbrot
./spinel-art mandelbrot --animate --delay 20

# 2. Conway's Game of Life
./spinel-art life --preset gun --steps 300 --delay 30
./spinel-art life --preset random --steps 300 --delay 30
./spinel-art life --preset pulsar --steps 200 --delay 50

# 3. 3D Spinning Donut
./spinel-art donut --frames 300 --delay 16

# Plain ASCII mode (supported by all visual commands)
./spinel-art mandelbrot --ascii
./spinel-art donut --ascii --frames 200 --delay 16

# 4. Benchmark comparison (CRuby vs Spinel)
./compare.sh
# With custom binary paths:
RUBY_BIN=/path/to/ruby SPINEL_BIN=/path/to/spinel ./compare.sh
```

---

## License

[MIT](LICENSE)

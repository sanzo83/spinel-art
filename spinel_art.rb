# spinel-art: Terminal visual art & benchmark CLI (CRuby / Spinel compatible)

# ---- Utilities ----

def now_ms
  Time.now.to_f * 1000.0
end

def parse_int(str, default_val)
  return default_val if str.nil?
  v = str.to_i
  v > 0 ? v : default_val
end

def parse_nonneg_int(str, default_val)
  return default_val if str.nil?
  v = str.to_i
  v >= 0 ? v : default_val
end

def parse_float(str, default_val)
  return default_val if str.nil?
  str.to_f
end

# Deterministic PRNG (LCG) so CRuby and Spinel produce identical grids
class FastRand
  def initialize(seed)
    @state = seed & 0x7fffffff
    @state = 123456789 if @state == 0
  end

  def next_int
    @state = (@state * 1103515245 + 12345) & 0x7fffffff
    @state
  end

  def next_float
    next_int.to_f / 2147483647.0
  end
end

# ---- Color Helpers ----

# Smooth cyclic 256-color palette (ANSI 256 color indices)
PALETTE = [
  17, 18, 19, 20, 21, 27, 33, 39, 45, 51,
  50, 49, 48, 47, 46, 82, 118, 154, 190, 226,
  220, 214, 208, 202, 196, 197, 198, 199, 200, 201,
  165, 129, 93, 57, 21, 20
]

ASCII_RAMP = ' .:-=+*#%@'

def mandel_color(iter, max_iter)
  return 16 if iter >= max_iter
  PALETTE[iter % PALETTE.length]
end

def mandel_char(iter, max_iter)
  return "@" if iter >= max_iter
  return " " if iter <= 1
  t = Math.log(iter.to_f) / Math.log(max_iter.to_f)
  idx = (t * (ASCII_RAMP.length - 2)).to_i + 1
  idx = 1 if idx < 1
  idx = ASCII_RAMP.length - 2 if idx > ASCII_RAMP.length - 2
  ASCII_RAMP[idx]
end

# ---- 1. Mandelbrot ----

def mandel_iter(cr, ci, max_iter)
  zr = 0.0
  zi = 0.0
  zr2 = 0.0
  zi2 = 0.0
  iter = 0
  while iter < max_iter && (zr2 + zi2) <= 4.0
    zi = 2.0 * zr * zi + ci
    zr = zr2 - zi2 + cr
    zr2 = zr * zr
    zi2 = zi * zi
    iter += 1
  end
  iter
end

def render_mandelbrot_frame(width, height, cx, cy, scale, max_iter, ascii_mode)
  buf = +""
  if ascii_mode
    aspect = 2.0
    dx = scale / width.to_f
    dy = (scale * height.to_f * aspect) / (width.to_f * height.to_f)
    x0 = cx - scale * 0.5
    y0 = cy - (scale * height.to_f * aspect / width.to_f) * 0.5

    y = 0
    while y < height
      ci = y0 + y.to_f * dy
      x = 0
      while x < width
        cr = x0 + x.to_f * dx
        iter = mandel_iter(cr, ci, max_iter)
        buf << mandel_char(iter, max_iter)
        x += 1
      end
      buf << "\n"
      y += 1
    end
  else
    # Half-block rendering: 2 vertical pixels per terminal row
    px_height = height * 2
    dx = scale / width.to_f
    dy = dx
    x0 = cx - (width.to_f * 0.5) * dx
    y0 = cy - (px_height.to_f * 0.5) * dy

    row = 0
    while row < height
      ci_top = y0 + (row * 2).to_f * dy
      ci_bot = y0 + (row * 2 + 1).to_f * dy
      prev_fg = -1
      prev_bg = -1

      x = 0
      while x < width
        cr = x0 + x.to_f * dx
        c_top = mandel_color(mandel_iter(cr, ci_top, max_iter), max_iter)
        c_bot = mandel_color(mandel_iter(cr, ci_bot, max_iter), max_iter)
        if c_top != prev_fg || c_bot != prev_bg
          buf << "\e[38;5;#{c_top};48;5;#{c_bot}m"
          prev_fg = c_top
          prev_bg = c_bot
        end
        buf << "▀"
        x += 1
      end
      buf << "\e[0m\n"
      row += 1
    end
  end
  buf
end

def run_mandelbrot(width, height, cx, cy, scale, max_iter, frames, ascii_mode, delay_ms)
  if frames <= 1
    t0 = now_ms
    frame = render_mandelbrot_frame(width, height, cx, cy, scale, max_iter, ascii_mode)
    elapsed = now_ms - t0
    print frame
    printf("Mandelbrot %dx%d (iter=%d, center=%.6f,%.6f, scale=%.6g) rendered in %.2f ms\n",
           width, height, max_iter, cx, cy, scale, elapsed)
    return
  end

  print "\e[2J\e[?25l"
  cur_scale = scale
  t_start = now_ms
  f = 0
  begin
    while f < frames
      t0 = now_ms
      frame = render_mandelbrot_frame(width, height, cx, cy, cur_scale, max_iter, ascii_mode)
      dt = now_ms - t0
      fps = dt > 0.001 ? (1000.0 / dt) : 9999.0
      print "\e[H"
      print frame
      printf("\e[0mMandelbrot Zoom | Frame %d/%d | scale=%.3e | %.2f ms (%.1f FPS)   \n",
             f + 1, frames, cur_scale, dt, fps)
      STDOUT.flush
      cur_scale *= 0.92
      sleep(delay_ms.to_f / 1000.0) if delay_ms > 0
      f += 1
    end
  ensure
    print "\e[?25h\e[0m"
    STDOUT.flush
  end
  total = now_ms - t_start
  printf("Completed %d frames in %.2f ms (avg %.2f ms/frame, %.1f FPS)\n",
         frames, total, total / frames.to_f, frames.to_f * 1000.0 / (total > 0.001 ? total : 0.001))
end

# ---- 2. Conway's Game of Life ----

def life_set(grid, w, h, x, y)
  gx = x % w
  gy = y % h
  grid[gy * w + gx] = 1
end

def life_init(w, h, preset, seed)
  grid = Array.new(w * h, 0)
  if preset == "gun"
    # Gosper Glider Gun
    ox = 2
    oy = 2
    coords = [
      [0,4],[0,5],[1,4],[1,5],
      [10,4],[10,5],[10,6],[11,3],[11,7],[12,2],[12,8],[13,2],[13,8],
      [14,5],[15,3],[15,7],[16,4],[16,5],[16,6],[17,5],
      [20,2],[20,3],[20,4],[21,2],[21,3],[21,4],[22,1],[22,5],
      [24,0],[24,1],[24,5],[24,6],
      [34,2],[34,3],[35,2],[35,3]
    ]
    i = 0
    while i < coords.length
      c = coords[i]
      life_set(grid, w, h, ox + c[0], oy + c[1])
      i += 1
    end
  elsif preset == "pulsar"
    cx = w / 2
    cy = h / 2
    offsets = [
      [2,1],[3,1],[4,1],[1,2],[1,3],[1,4],[6,2],[6,3],[6,4],[2,6],[3,6],[4,6]
    ]
    i = 0
    while i < offsets.length
      o = offsets[i]
      dx = o[0]
      dy = o[1]
      life_set(grid, w, h, cx + dx, cy + dy)
      life_set(grid, w, h, cx - dx, cy + dy)
      life_set(grid, w, h, cx + dx, cy - dy)
      life_set(grid, w, h, cx - dx, cy - dy)
      i += 1
    end
  else
    rng = FastRand.new(seed)
    i = 0
    n = w * h
    while i < n
      grid[i] = (rng.next_int % 100) < 28 ? 1 : 0
      i += 1
    end
  end
  grid
end

def life_step(src, dst, w, h)
  alive = 0
  y = 0
  while y < h
    ym = y == 0 ? h - 1 : y - 1
    yp = y == h - 1 ? 0 : y + 1
    row_m = ym * w
    row_c = y * w
    row_p = yp * w

    x = 0
    while x < w
      xm = x == 0 ? w - 1 : x - 1
      xp = x == w - 1 ? 0 : x + 1

      neighbors = src[row_m + xm] + src[row_m + x] + src[row_m + xp] +
                  src[row_c + xm] +                  src[row_c + xp] +
                  src[row_p + xm] + src[row_p + x] + src[row_p + xp]

      cell = src[row_c + x]
      nxt = (neighbors == 3 || (cell == 1 && neighbors == 2)) ? 1 : 0
      dst[row_c + x] = nxt
      alive += nxt
      x += 1
    end
    y += 1
  end
  alive
end

def render_life_frame(grid, w, h, ascii_mode)
  buf = +""
  if ascii_mode
    y = 0
    while y < h
      row = y * w
      x = 0
      while x < w
        buf << (grid[row + x] == 1 ? "#" : ".")
        x += 1
      end
      buf << "\n"
      y += 1
    end
  else
    rows = h / 2
    r = 0
    while r < rows
      row_top = (r * 2) * w
      row_bot = (r * 2 + 1) * w
      x = 0
      while x < w
        t = grid[row_top + x]
        b = grid[row_bot + x]
        if t == 1 && b == 1
          buf << "\e[38;5;46m█"
        elsif t == 1 && b == 0
          buf << "\e[38;5;82m▀"
        elsif t == 0 && b == 1
          buf << "\e[38;5;40m▄"
        else
          buf << "\e[38;5;235m·"
        end
        x += 1
      end
      buf << "\e[0m\n"
      r += 1
    end
  end
  buf
end

def run_life(width, height, steps, preset, seed, ascii_mode, delay_ms)
  grid_h = ascii_mode ? height : height * 2
  cur = life_init(width, grid_h, preset, seed)
  nxt = Array.new(width * grid_h, 0)

  print "\e[2J\e[?25l"
  t_start = now_ms
  s = 0
  begin
    while s < steps
      t0 = now_ms
      alive = life_step(cur, nxt, width, grid_h)
      tmp = cur
      cur = nxt
      nxt = tmp
      frame = render_life_frame(cur, width, grid_h, ascii_mode)
      dt = now_ms - t0
      fps = dt > 0.001 ? (1000.0 / dt) : 9999.0

      print "\e[H"
      print frame
      printf("\e[0mGame of Life (%s) %dx%d | Gen %d/%d | Alive: %d | %.2f ms (%.1f FPS)   \n",
             preset, width, grid_h, s + 1, steps, alive, dt, fps)
      STDOUT.flush
      sleep(delay_ms.to_f / 1000.0) if delay_ms > 0
      s += 1
    end
  ensure
    print "\e[?25h\e[0m"
    STDOUT.flush
  end
  total = now_ms - t_start
  printf("Simulated %d generations in %.2f ms (avg %.2f ms/gen)\n",
         steps, total, total / steps.to_f)
end

# ---- 3. 3D Spinning Donut ----

DONUT_CHARS = '.,-~:;=!*#$@'
DONUT_COLORS = [238, 240, 24, 31, 38, 45, 51, 87, 123, 159, 195, 231]

def render_donut_frame(width, height, a_ang, b_ang, ascii_mode)
  size = width * height
  zbuf = Array.new(size, 0.0)
  lbuf = Array.new(size, -1)

  sin_a = Math.sin(a_ang)
  cos_a = Math.cos(a_ang)
  sin_b = Math.sin(b_ang)
  cos_b = Math.cos(b_ang)

  k2 = 5.0
  k1_x = width.to_f * k2 * 3.0 / (8.0 * 3.0)
  k1_y = height.to_f * k2 * 3.0 / (8.0 * 2.0)

  theta = 0.0
  while theta < 6.2831853
    cos_t = Math.cos(theta)
    sin_t = Math.sin(theta)
    circle_x = 2.0 + cos_t
    circle_y = sin_t

    phi = 0.0
    while phi < 6.2831853
      cos_p = Math.cos(phi)
      sin_p = Math.sin(phi)

      x = circle_x * (cos_b * cos_p + sin_a * sin_b * sin_p) - circle_y * cos_a * sin_b
      y = circle_x * (sin_b * cos_p - sin_a * cos_b * sin_p) + circle_y * cos_a * cos_b
      z = k2 + cos_a * circle_x * sin_p + circle_y * sin_a
      ooz = 1.0 / z

      xp = (width.to_f * 0.5 + k1_x * ooz * x).to_i
      yp = (height.to_f * 0.5 - k1_y * ooz * y).to_i

      if xp >= 0 && xp < width && yp >= 0 && yp < height
        lum = cos_p * cos_t * sin_b - cos_a * cos_t * sin_p -
              sin_a * sin_t + cos_b * (cos_a * sin_t - cos_t * sin_a * sin_p)
        if lum > 0.0
          idx = yp * width + xp
          if ooz > zbuf[idx]
            zbuf[idx] = ooz
            li = (lum * 8.0).to_i
            li = 0 if li < 0
            li = 11 if li > 11
            lbuf[idx] = li
          end
        end
      end

      phi += 0.025
    end
    theta += 0.07
  end

  buf = +""
  y = 0
  while y < height
    row = y * width
    prev_c = -1
    x = 0
    while x < width
      li = lbuf[row + x]
      if li < 0
        if !ascii_mode && prev_c != 0
          buf << "\e[0m"
          prev_c = 0
        end
        buf << " "
      else
        if ascii_mode
          buf << DONUT_CHARS[li]
        else
          col = DONUT_COLORS[li]
          if col != prev_c
            buf << "\e[38;5;#{col}m"
            prev_c = col
          end
          buf << DONUT_CHARS[li]
        end
      end
      x += 1
    end
    buf << "\e[0m" unless ascii_mode
    buf << "\n"
    y += 1
  end
  buf
end

def run_donut(width, height, frames, ascii_mode, delay_ms)
  print "\e[2J\e[?25l"
  a_ang = 0.0
  b_ang = 0.0
  t_start = now_ms
  f = 0
  begin
    while f < frames
      t0 = now_ms
      frame = render_donut_frame(width, height, a_ang, b_ang, ascii_mode)
      dt = now_ms - t0
      fps = dt > 0.001 ? (1000.0 / dt) : 9999.0

      print "\e[H"
      print frame
      printf("\e[0m3D Spinning Donut %dx%d | Frame %d/%d | %.2f ms (%.1f FPS)   \n",
             width, height, f + 1, frames, dt, fps)
      STDOUT.flush

      a_ang += 0.07
      b_ang += 0.04
      sleep(delay_ms.to_f / 1000.0) if delay_ms > 0
      f += 1
    end
  ensure
    print "\e[?25h\e[0m"
    STDOUT.flush
  end
  total = now_ms - t_start
  printf("Rendered %d frames in %.2f ms (avg %.2f ms/frame, %.1f FPS)\n",
         frames, total, total / frames.to_f, frames.to_f * 1000.0 / (total > 0.001 ? total : 0.001))
end

# ---- 4. Pure Compute Benchmark ----

def run_bench
  puts "=== spinel-art Pure Compute Benchmark ==="

  # Bench 1: Mandelbrot 400x200, max_iter=500
  mw = 400
  mh = 200
  max_iter = 500
  t0 = now_ms
  checksum_m = 0
  y = 0
  while y < mh
    ci = -1.2 + (2.4 * y.to_f / mh.to_f)
    x = 0
    while x < mw
      cr = -2.0 + (2.8 * x.to_f / mw.to_f)
      checksum_m += mandel_iter(cr, ci, max_iter)
      x += 1
    end
    y += 1
  end
  t_mandel = now_ms - t0
  printf("[1] Mandelbrot (400x200, iter=500):   %8.2f ms  (checksum=%d)\n", t_mandel, checksum_m)

  # Bench 2: Game of Life 160x80, 400 generations
  lw = 160
  lh = 80
  gens = 400
  cur = life_init(lw, lh, "random", 42)
  nxt = Array.new(lw * lh, 0)
  t0 = now_ms
  last_alive = 0
  g = 0
  while g < gens
    last_alive = life_step(cur, nxt, lw, lh)
    tmp = cur
    cur = nxt
    nxt = tmp
    g += 1
  end
  t_life = now_ms - t0
  printf("[2] Game of Life (160x80, 400 gens):  %8.2f ms  (alive=%d)\n", t_life, last_alive)

  # Bench 3: 3D Donut 80x40, 120 frames
  dw = 80
  dh = 40
  dframes = 120
  t0 = now_ms
  total_chars = 0
  a_ang = 0.0
  b_ang = 0.0
  f = 0
  while f < dframes
    s = render_donut_frame(dw, dh, a_ang, b_ang, true)
    total_chars += s.length
    a_ang += 0.07
    b_ang += 0.04
    f += 1
  end
  t_donut = now_ms - t0
  printf("[3] 3D Donut (80x40, 120 frames):     %8.2f ms  (bytes=%d)\n", t_donut, total_chars)

  total = t_mandel + t_life + t_donut
  puts "-----------------------------------------"
  printf("TOTAL:                                %8.2f ms\n", total)
end

# ---- CLI Entry Point ----

def print_help
  puts <<~HELP
    spinel-art - Terminal Visual Art & Benchmark CLI (Ruby / Spinel AOT)

    Usage:
      spinel-art <command> [options]

    Commands:
      mandelbrot    Render Mandelbrot fractal (static or real-time zoom)
      life          Run Conway's Game of Life in the terminal
      donut         Spin a 3D shaded torus (donut)
      bench         Run pure-compute benchmark (great for CRuby vs Spinel!)
      help          Show this help

    Common Options:
      --width N     Terminal width in columns (default: 80)
      --height N    Terminal height in rows (default: 30)
      --ascii       Use plain ASCII characters instead of ANSI color
      --delay MS    Delay between animation frames in ms (default: 0)

    Mandelbrot Options:
      --iter N      Max iterations (default: 120)
      --frames N    Number of zoom frames; >1 animates zoom (default: 1)
      --animate     Shortcut for zooming into Seahorse Valley (60 frames)
      --cx FLOAT    Center real coordinate (default: -0.5)
      --cy FLOAT    Center imag coordinate (default: 0.0)
      --scale FLOAT Initial view width (default: 3.2)

    Game of Life Options:
      --steps N     Number of generations (default: 150)
      --preset NAME Pattern: gun | random | pulsar (default: gun)
      --seed N      Random seed for 'random' preset (default: 42)

    Donut Options:
      --frames N    Number of frames (default: 180)

    Examples:
      spinel-art mandelbrot
      spinel-art mandelbrot --animate
      spinel-art life --preset gun --steps 200 --delay 30
      spinel-art donut --frames 200 --delay 16
      spinel-art bench
  HELP
end

def main
  cmd = ARGV.length > 0 ? ARGV[0] : "help"
  if cmd == "-h" || cmd == "--help" || cmd == "help"
    print_help
    return
  end

  width = 80
  height = 28
  ascii_mode = false
  delay_ms = 0
  iter = 120
  frames = -1
  cx = -0.5
  cy = 0.0
  scale = 3.2
  steps = 150
  preset = "gun"
  seed = 42
  animate = false

  i = 1
  while i < ARGV.length
    arg = ARGV[i]
    if arg == "--width" && i + 1 < ARGV.length
      width = parse_int(ARGV[i + 1], width)
      i += 2
    elsif arg == "--height" && i + 1 < ARGV.length
      height = parse_int(ARGV[i + 1], height)
      i += 2
    elsif arg == "--ascii"
      ascii_mode = true
      i += 1
    elsif arg == "--delay" && i + 1 < ARGV.length
      delay_ms = parse_nonneg_int(ARGV[i + 1], delay_ms)
      i += 2
    elsif arg == "--iter" && i + 1 < ARGV.length
      iter = parse_int(ARGV[i + 1], iter)
      i += 2
    elsif arg == "--frames" && i + 1 < ARGV.length
      frames = parse_int(ARGV[i + 1], 1)
      i += 2
    elsif arg == "--animate"
      animate = true
      i += 1
    elsif arg == "--cx" && i + 1 < ARGV.length
      cx = parse_float(ARGV[i + 1], cx)
      i += 2
    elsif arg == "--cy" && i + 1 < ARGV.length
      cy = parse_float(ARGV[i + 1], cy)
      i += 2
    elsif arg == "--scale" && i + 1 < ARGV.length
      scale = parse_float(ARGV[i + 1], scale)
      i += 2
    elsif arg == "--steps" && i + 1 < ARGV.length
      steps = parse_int(ARGV[i + 1], steps)
      i += 2
    elsif arg == "--preset" && i + 1 < ARGV.length
      preset = ARGV[i + 1]
      i += 2
    elsif arg == "--seed" && i + 1 < ARGV.length
      seed = parse_int(ARGV[i + 1], seed)
      i += 2
    else
      i += 1
    end
  end

  if cmd == "mandelbrot"
    if animate
      cx = -0.743643887037151
      cy = 0.131825904205330
      frames = 60 if frames < 0
      iter = 200 if iter == 120
    else
      frames = 1 if frames < 0
    end
    run_mandelbrot(width, height, cx, cy, scale, iter, frames, ascii_mode, delay_ms)
  elsif cmd == "life"
    run_life(width, height, steps, preset, seed, ascii_mode, delay_ms)
  elsif cmd == "donut"
    frames = 180 if frames < 0
    run_donut(width, height, frames, ascii_mode, delay_ms)
  elsif cmd == "bench"
    run_bench
  else
    puts "Unknown command: #{cmd}"
    print_help
  end
end

main

//! zig build-lib digit_detection.zig -dynamic -O ReleaseFast -target x86_64-windows-gnu -fstrip -fsingle-threaded -fno-unwind-tables -fno-entry -fno-compiler-rt -fno-emit-implib -femit-bin="digit_detection64.dll"
//! zig build-lib digit_detection.zig -dynamic -O ReleaseFast -target x86-windows-gnu -fstrip -fsingle-threaded -fno-unwind-tables -fno-entry -fno-compiler-rt -fno-emit-implib -femit-bin="digit_detection32.dll"
const MAX_TEMPLATES = 11;
const MAX_TW = 15;
const MAX_TH = 15;
const MAX_PIX = MAX_TW * MAX_TH;

const VERSION_MAJOR = 0;
const VERSION_MINOR = 0;
const VERSION_PATCH = 0;

const Template = struct {
    w: c_int,
    h: c_int,
    n: c_int,
    ch: u16,
    px: [MAX_PIX]i16,
    py: [MAX_PIX]i16,
    val: [MAX_PIX]u16,
};

var g_t: [MAX_TEMPLATES]Template = @import("templates.zon");

var g_dark: c_int = 60;
var g_bright: c_int = 240;
var g_near: c_int = 3;

var g_imgDark: c_int = 100;
var g_imgBright: c_int = 200;

inline fn grayAt(scan0: [*]const u8, stride: c_int, x: c_int, y: c_int) c_int {
    const off: isize = @as(isize, y) * @as(isize, stride) + @as(isize, x) * 4;
    const base: isize = @bitCast(@intFromPtr(scan0));
    const p: [*]const u8 = @ptrFromInt(@as(usize, @bitCast(base + off)));
    return @divTrunc(@as(c_int, p[0]) + p[1] + p[2], 3);
}

export fn version() c_int {
    return (VERSION_MAJOR << 16) | (VERSION_MINOR << 8) | VERSION_PATCH;
}

//export fn set_params(dark: c_int, bright: c_int, nearDist: c_int, imgDark: c_int, imgBright: c_int) void {
//    g_dark = dark;
//    g_bright = bright;
//    g_near = nearDist;
//    g_imgDark = imgDark;
//    g_imgBright = imgBright;
//}

fn findTemplate(ch: c_int) ?*const Template {
    for (&g_t) |*t| {
        if (t.ch == ch) return t;
    }
    return null;
}

export fn get_template_width(ch: c_int) c_int {
    return if (findTemplate(ch)) |t| t.w else 0;
}

export fn get_template_height(ch: c_int) c_int {
    return if (findTemplate(ch)) |t| t.h else 0;
}

export fn get_template_dimensions(ch: c_int, w: *c_int, h: *c_int) c_int {
    const t = findTemplate(ch) orelse return 0;
    w.* = t.w;
    h.* = t.h;
    return 1;
}

//export fn add_template(ch: c_int, scan0: [*]const u8, stride: c_int, w: c_int, h: c_int) c_int {
//    if (g_count >= MAX_TEMPLATES or w <= 0 or h <= 0 or w > MAX_TW or h > MAX_TH)
//        return -1;
//
//    const uw: usize = @intCast(w);
//    const uh: usize = @intCast(h);
//
//    var g: [MAX_PIX]u8 = undefined;
//    for (0..uh) |j| {
//        for (0..uw) |i| {
//            g[j * uw + i] = @intCast(grayAt(scan0, stride, @intCast(i), @intCast(j)));
//        }
//    }
//
//    const t = &g_t[@intCast(g_count)];
//    t.ch = @truncate(@as(c_uint, @bitCast(ch)));
//    t.w = w;
//    t.h = h;
//    t.n = 0;
//
//    var keep = false;
//
//    for (0..uh) |j| {
//        for (0..uw) |i| {
//            const v = g[j * uw + i];
//            keep = false;
//            if (v < g_dark) {
//                keep = true;
//            } else if (v >= g_bright) {
//                var dj: c_int = -g_near;
//                search: while (dj <= g_near) : (dj += 1) {
//                    var di: c_int = -g_near;
//                    while (di <= g_near) : (di += 1) {
//                        const xx = @as(c_int, @intCast(i)) + di;
//                        const yy = @as(c_int, @intCast(j)) + dj;
//                        if (xx >= 0 and yy >= 0 and xx < w and yy < h and
//                            g[@intCast(yy * w + xx)] < g_dark)
//                        {
//                            keep = true;
//                            break :search;
//                        }
//                    }
//                }
//            }
//            if (keep) {
//                const n: usize = @intCast(t.n);
//                t.px[n] = @intCast(i);
//                t.py[n] = @intCast(j);
//                t.val[n] = v;
//                t.n += 1;
//            }
//        }
//    }
//
//    if (t.n < 8) return -2;
//    const index = g_count;
//    g_count += 1;
//    return index;
//}

fn scoreAt(t: *const Template, scan0: [*]const u8, stride: c_int, bw: c_int, bh: c_int, x: c_int, y: c_int) c_int {
    if (x < 0 or y < 0 or x + t.w > bw or y + t.h > bh) return 0;
    var ok: c_int = 0;
    for (0..@intCast(t.n)) |k| {
        const v = grayAt(scan0, stride, x + t.px[k], y + t.py[k]);
        const hit = if (t.val[k] < g_dark) v < g_imgDark else v >= g_imgBright;
        if (hit) ok += 1;
    }
    return @divTrunc(ok * 1000, t.n);
}

export fn read_char(
    scan0: ?[*]const u8,
    stride: c_int,
    bw: c_int,
    bh: c_int,
    x: c_int,
    y: c_int,
    maxShift: c_int,
    outScore: ?*c_int,
    outX: ?*c_int,
    outY: ?*c_int,
) c_int {
    if (scan0 == null) return -1;
    var best: ?usize = null;
    var bestS: c_int = 0;
    var bestX = x;
    var bestY = y;

    for (&g_t, 0..) |*t, i| {
        var tb: c_int = 0;
        var tx = x;
        var ty = y;
        var dy: c_int = -maxShift;
        while (dy <= maxShift) : (dy += 1) {
            var dx: c_int = -maxShift;
            while (dx <= maxShift) : (dx += 1) {
                const s = scoreAt(t, scan0.?, stride, bw, bh, x + dx, y + dy);
                if (s > tb) {
                    tb = s;
                    tx = x + dx;
                    ty = y + dy;
                }
            }
        }
        if (tb > bestS) {
            bestS = tb;
            best = i;
            bestX = tx;
            bestY = ty;
        }
    }

    if (outScore) |p| p.* = bestS;
    if (outX) |p| p.* = bestX;
    if (outY) |p| p.* = bestY;
    return if (best) |b| g_t[b].ch else 0;
}

export fn find_char(
    ch: c_int,
    scan0: ?[*]const u8,
    stride: c_int,
    bw: c_int,
    bh: c_int,
    rx: c_int,
    ry: c_int,
    rw: c_int,
    rh: c_int,
    outX: ?*c_int,
    outY: ?*c_int,
) c_int {
    if (scan0 == null) return -1;
    var bestS: c_int = 0;
    var bx: c_int = -1;
    var by: c_int = -1;
    for (&g_t) |*t| {
        if (t.ch != ch) continue;
        var y = ry;
        while (y + t.h <= ry + rh) : (y += 1) {
            var x = rx;
            while (x + t.w <= rx + rw) : (x += 1) {
                const s = scoreAt(t, scan0.?, stride, bw, bh, x, y);
                if (s > bestS) {
                    bestS = s;
                    bx = x;
                    by = y;
                }
            }
        }
    }
    if (outX) |p| p.* = bx;
    if (outY) |p| p.* = by;
    return bestS;
}

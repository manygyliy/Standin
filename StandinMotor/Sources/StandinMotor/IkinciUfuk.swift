import Foundation

// İkinci ufuk görüşü: GPT'nin revize 1 teslimindeki Ufuk.swift, gri girdiye uyarlanmış hali.
struct GriResim {
  let genislik, yukseklik: Int
  var p: [Float]                    // doğrusal parlaklık
  func l(_ x: Int, _ y: Int) -> Double { Double(p[y * genislik + x]) }
}

private struct Dogru {
  let x, y, dx, dy, len: Double
  var c: Double { dy * x - dx * y }
  func residual(_ a: Double, _ b: Double) -> Double {
    let u = a - x
    let v = b - y
    return abs(dx * v - dy * u) / max(1, sqrt(u * u + v * v))
  }
}
/// Gradyan yönü tutarlı bağlı bölgelerde asal eksenle doğru uydur.
private func segments(_ r: GriResim) throws -> ([Dogru], Double, Double) {
  let step = max(1, max(r.genislik, r.yukseklik) / 850)
  let w = r.genislik / step
  let h = r.yukseklik / step
  if w < 12 || h < 12 { return ([], 0, 0) }
  var lum = [Double](repeating: 0, count: w * h)
  for y in 0..<h {
    try Task.checkCancellation()
    for x in 0..<w { lum[y * w + x] = r.l(x * step, y * step) }
  }
  var gx = lum
  var gy = lum
  var mag = [Double](repeating: 0, count: w * h)
  var ids = [Int]()
  for y in 2..<h - 2 {
    for x in 2..<w - 2 {
      let i = y * w + x
      let a = lum[i + w + 1] - lum[i - w - 1]
      let b = lum[i - w + 1] - lum[i + w - 1]
      let u = 2 * (lum[i + 1] - lum[i - 1]) + a + b
      let v = 2 * (lum[i + w] - lum[i - w]) + a - b
      let m = hypot(u, v)
      if m > 0.105 && m.isFinite {
        mag[i] = m
        gx[i] = u / m
        gy[i] = v / m
        ids.append(i)
      }
    }
  }
  ids.sort { mag[$0] > mag[$1] }
  let offsets = [-w - 1, -w, -w + 1, -1, 1, w - 1, w, w + 1]
  var lines = [Dogru]()
  for id in ids where mag[id] > 0 {
    var queue = [id]
    var n = 0
    var x = 0.0
    var y = 0.0
    var xx = 0.0
    var xy = 0.0
    var yy = 0.0
    let u = gx[id]
    let v = gy[id]
    mag[id] = 0
    while n < queue.count {
      let i = queue[n]
      n += 1
      let a = Double(i % w)
      let b = Double(i / w)
      x += a
      y += b
      xx += a * a
      xy += a * b
      yy += b * b
      for offset in offsets {
        let j = i + offset
        if mag[j] > 0 && gx[j] * u + gy[j] * v > 0.963 {
          mag[j] = 0
          queue.append(j)
        }
      }
    }
    if n < 18 { continue }
    let count = Double(n)
    x /= count
    y /= count
    xx = xx / count - x * x
    yy = yy / count - y * y
    xy = xy / count - x * y
    let theta = 0.5 * atan2(2 * xy, xx - yy)
    let dx = cos(theta)
    let dy = sin(theta)
    let d = hypot(xx - yy, 2 * xy)
    let len = sqrt(max(0, 6 * (xx + yy + d)))
    if len < max(14, Double(w) * 0.018) || xx + yy - d > 12 { continue }
    lines.append(Dogru(x: x, y: y, dx: dx, dy: dy, len: len))
  }
  return (lines.sorted { $0.len > $1.len }, Double(w), Double(h))
}
private struct Peak {
  var x, y, score, spread: Double
  var n: Int
}
private func peak(_ lines: [Dogru], _ w: Double, _ h: Double) throws -> Peak? {
  let use = Array(lines.filter { abs($0.dy) > 0.055 && abs($0.dy) < 0.94 }.prefix(140))
  guard use.count >= 3 else { return nil }
  var best = Peak(x: 0, y: 0, score: 0, spread: 0, n: 0)
  for i in use.indices {
    try Task.checkCancellation()
    let a = use[i]
    for j in (i + 1)..<use.count {
      let b = use[j]
      let det = a.dx * b.dy - a.dy * b.dx
      if abs(det) < 0.13 { continue }
      let x = (a.dx * b.c - b.dx * a.c) / det
      let y = (a.dy * b.c - b.dy * a.c) / det
      if y < 0 || y > h || x < -w * 1.5 || x > w * 2.5 { continue }
      var score = 0.0
      var n = 0
      var xx = 0.0
      var xy = 0.0
      var yy = 0.0
      for l in use {
        let e = l.residual(x, y) * min(120, l.len) / 1.25
        if e >= 1 { continue }
        let weight = min(l.len, w * 0.23) * sqrt(l.len / 60) * (1 - e * e)
        n += 1
        score += weight
        xx += weight * l.dx * l.dx
        xy += weight * l.dx * l.dy
        yy += weight * l.dy * l.dy
      }
      if n < 3 || score <= 0 { continue }
      let spread = sqrt(max(0, xx * yy - xy * xy)) / score
      score *= min(1, spread * 4) / sqrt(1 + pow(x / w - 0.5, 2))
      if score > best.score { best = Peak(x: x, y: y, score: score, spread: spread, n: n) }
    }
  }
  if best.score == 0 { return nil }
  for _ in 0..<3 {
    var a = 0.0
    var b = 0.0
    var c = 0.0
    var d = 0.0
    var e = 0.0
    for l in lines.prefix(220) {
      let err = l.residual(best.x, best.y) * min(80, l.len) / 1.25
      if err >= 1 { continue }
      let wt =
        (1 - err * err) * l.len * l.len
        / max(0.06 * w * w, pow(l.x - best.x, 2) + pow(l.y - best.y, 2))
      a += wt * l.dy * l.dy
      b -= wt * l.dx * l.dy
      c += wt * l.dx * l.dx
      d += wt * l.c * l.dy
      e -= wt * l.c * l.dx
    }
    let det = a * c - b * b
    if det > 1e-10 {
      best.x = (d * c - e * b) / det
      best.y = (e * a - d * b) / det
    }
  }
  return best
}
/// Ufkun orta düşeydeki yeri, eğimi (dy/dx) ve güveni.
func ikinciUfuk(_ sahne: GriResim) throws -> (y: Double, egim: Double, guven: Double)? {
  let (lines, w, h) = try segments(sahne)
  guard w > 0 && h > 0 else { return nil }
  let scale = Double(sahne.yukseklik) / h
  func result(_ y: Double, _ tilt: Double, _ confidence: Double) -> (y: Double, egim: Double, guven: Double)? {
    y >= 0 && y <= h ? (y * scale, tilt, confidence) : nil
  }
  let sea = try shoreline(sahne)
  let main = try peak(lines, w, h)
  let verticals = lines.filter { abs($0.dx) < 0.16 && $0.len > 25 }
  if sea.1 > 0.55 && verticals.count < 20 && lines.count < 350 && (main?.score ?? 0) < w * 0.5 {
    return result(sea.0 / scale, sea.2, 0.52)
  }
  guard let p = main else { return nil }
  let strength = p.score / w
  let rd = road(lines, w, h)
  if rd.2 > 0.10 && abs(rd.0 - w / 2) < w * 0.25 && (strength < 0.6 || verticals.count < 15)
    && p.n >= 10
  {
    return result(rd.1, 0, 0.54)
  }
  guard
    strength > 0.6 && p.n >= 14 && (strength > 1 || p.spread > 0.15) && p.y > 0.12 * h
      && p.y < 0.9 * h
  else { return nil }
  let other = try peak(lines.filter { $0.residual(p.x, p.y) * min(100, $0.len) > 2 }, w, h)
  var tilt = verticals.count > 50 ? -roll(lines, w, h, p) : 0
  var y = p.y + tilt * (w / 2 - p.x)
  if let v = other, v.score > w * 0.45 {
    let diff = v.x - p.x
    if abs(diff) > w && abs(p.x - w / 2) > w * 0.25 && abs(v.x - w / 2) > w * 0.25
      && (p.x - w / 2) * (v.x - w / 2) < 0 && abs((v.y - p.y) / diff) < 0.08
    {
      tilt = (v.y - p.y) / diff
      y = p.y + tilt * (w / 2 - p.x)
    } else if hypot(diff, p.y - v.y) < h * 0.05 {
      y = (p.y + v.y) / 2 + tilt * (w / 2 - p.x)
    }
  }
  let agreement = rd.2 > 0.08 && abs(rd.1 - y) < h * 0.015 && abs(rd.0 - p.x) < w * 0.1
  let q = agreement && p.spread > 0.18 ? 0.72 : min(0.55, strength * 0.48)
  return result(y, tilt, q)
}
private func roll(_ lines: [Dogru], _ w: Double, _ h: Double, _ p: Peak) -> Double {
  let ls = lines.filter { abs($0.dx) < 0.25 && $0.len > 25 }
  var b = 0.0
  var m = 0.0
  for _ in 0..<5 {
    var sum = 0.0
    var sx = 0.0
    var sy = 0.0
    var sxx = 0.0
    var sxy = 0.0
    for l in ls {
      let x = l.x / w - 0.5
      let y = l.dx / l.dy
      let weight = l.len * l.len / (1 + pow((y - b - m * x) / 0.025, 2))
      sum += weight
      sx += weight * x
      sy += weight * y
      sxx += weight * x * x
      sxy += weight * x * y
    }
    let det = (sxx + sum * 0.002) * sum - sx * sx
    if det > 0 {
      m = (sum * sxy - sx * sy) / det
      b = (sy - m * sx) / sum
    }
  }
  return b
}
private func shoreline(_ r: GriResim) throws -> (Double, Double, Double) {
  let w = r.genislik
  let h = r.yukseklik
  if w < 80 || h < 80 { return (0, 0, 0) }
  let s = max(1, w / 160)
  let d = max(2, h / 180)
  var best = 0.0
  var at = 0.0
  var slope = 0.0
  for k in -4...4 {
    try Task.checkCancellation()
    let tilt = Double(k) * 0.01
    for j in stride(from: 4 * d, to: h - 4 * d, by: max(1, d / 2)) {
      var hits = 0
      var total = 0
      for x in stride(from: 0, to: w, by: s) {
        let y = j + Int(tilt * Double(x - w / 2))
        if y < 4 * d || y >= h - 4 * d { continue }
        total += 1
        let a = r.l(x, y - d)
        let b = r.l(x, y + d)
        let c = r.l(x, y - 3 * d)
        let e = r.l(x, y + 3 * d)
        if abs(a - b) > 0.055 && abs(a - b) > 1.6 * (abs(c - a) + abs(e - b)) { hits += 1 }
      }
      let strength = Double(hits) / Double(max(1, total))
      if strength > best {
        best = strength
        at = Double(j)
        slope = tilt
      }
    }
  }
  return (at, best, slope)
}
private func road(_ lines: [Dogru], _ w: Double, _ h: Double) -> (Double, Double, Double) {
  let ls = lines.filter {
    $0.y > 0.42 * h && abs($0.dy) > 0.21 && abs($0.dy) < 0.999 && $0.len > 18
  }.prefix(100)
  var best = 0.0
  var u = 0.0
  var v = 0.0
  for a in ls where a.dy > 0 {
    for b in ls where b.dy < 0 {
      let det = a.dx * b.dy - a.dy * b.dx
      if abs(det) < 0.22 { continue }
      let x = (a.dx * b.c - b.dx * a.c) / det
      let y = (a.dy * b.c - b.dy * a.c) / det
      if y < 0.08 * h || y > 0.76 * h || x < 0.05 * w || x > 0.95 * w || x > a.x || x < b.x
        || y > min(a.y, b.y) - 0.04 * h
      {
        continue
      }
      var left = 0.0
      var right = 0.0
      for l in ls where l.y > y + 0.04 * h {
        let e = l.residual(x, y) * min(100, l.len) / 1.8
        if e > 1 { continue }
        let score = min(w * 0.2, l.len) * (1 - e * e) * pow(l.y / h, 2)
        if l.dy > 0 { right += score } else { left += score }
      }
      let score = sqrt(left * right)
      if score > best {
        best = score
        u = x
        v = y
      }
    }
  }
  return (u, v, best / w)
}

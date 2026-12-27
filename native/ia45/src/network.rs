//! Exact layer layout of LifeQuest neural.py. Four dilated 1D convolutions,
//! four attention heads with tiled queries, feedforward and two optional heads.
use super::{CLASSES, FEATURES, WIDTH as D};
use matrixmultiply::sgemm;
const H: usize = D / 4;
const BLOCK: usize = 64;

struct Params<'a>(&'a [f32]);
impl<'a> Params<'a> {
    fn take(&mut self, n: usize) -> &'a [f32] {
        let (data, tail) = self.0.split_at(n);
        self.0 = tail;
        data
    }
    fn affine(&mut self, x: &[f32], k: usize, col: usize) -> Vec<f32> {
        let mut y = vec![0.; x.len() / k * col];
        product(x, self.take(col * k), k, col, true, &mut y);
        let bias = self.take(col);
        for row in y.chunks_exact_mut(col) {
            for (v, b) in row.iter_mut().zip(bias) {
                *v += b;
            }
        }
        y
    }
    fn norm(&mut self, x: &mut [f32]) {
        let scale = self.take(D);
        let bias = self.take(D);
        for row in x.chunks_exact_mut(D) {
            let mean = sum(row) / D as f32;
            let mut sq = [0.; D];
            for (s, v) in sq.iter_mut().zip(row.iter_mut()) {
                *v -= mean;
                *s = *v * *v;
            }
            let den = (sum(&sq) / D as f32 + 1e-5).sqrt();
            for i in 0..D {
                row[i] = row[i] / den * scale[i] + bias[i];
            }
        }
    }
}

fn product(a: &[f32], b: &[f32], k: usize, n: usize, transpose: bool, c: &mut [f32]) {
    let m = a.len() / k;
    assert_eq!(a.len(), m * k);
    assert_eq!(b.len(), k * n);
    assert_eq!(c.len(), m * n);
    let (br, bc) = if transpose {
        (1, k as isize)
    } else {
        (n as isize, 1)
    };
    // SAFETY: checked dimensions and contiguous slices, c is uniquely borrowed.
    unsafe {
        sgemm(
            m,
            k,
            n,
            1.,
            a.as_ptr(),
            k as isize,
            1,
            b.as_ptr(),
            br,
            bc,
            0.,
            c.as_mut_ptr(),
            n as isize,
            1,
        )
    }
}
fn sum(x: &[f32]) -> f32 {
    let mut acc = [0.; 8];
    let mut pieces = x.chunks_exact(8);
    for chunk in pieces.by_ref() {
        for j in 0..8 {
            acc[j] += chunk[j];
        }
    }
    ((acc[0] + acc[1]) + (acc[2] + acc[3]))
        + ((acc[4] + acc[5]) + (acc[6] + acc[7]))
        + pieces.remainder().iter().sum::<f32>()
}
fn gelu(x: f32) -> f32 {
    let a = x.abs() * std::f32::consts::FRAC_1_SQRT_2;
    let t = 1. / (1. + 0.3275911 * a);
    let p = ((((1.061405429 * t - 1.453152027) * t + 1.421413741) * t - 0.284496736) * t
        + 0.254829592)
        * t;
    0.5 * x * (1. + x.signum() * (1. - p * (-a * a).exp()))
}
fn soft(row: &mut [f32]) {
    let max = row.iter().copied().fold(f32::NEG_INFINITY, f32::max);
    for v in row.iter_mut() {
        *v = (*v - max).exp();
    }
    let den = sum(row);
    for v in row {
        *v /= den;
    }
}

fn attention(qkv: &[f32], n: usize) -> Vec<f32> {
    let mut result = vec![0.; n * D];
    let mut q = vec![0.; n * H];
    let mut k = q.clone();
    let mut v = q.clone();
    let mut scores = vec![0.; BLOCK.min(n) * n];
    let mut head = vec![0.; BLOCK.min(n) * H];
    for h in 0..4 {
        for i in 0..n {
            let start = 3 * i * D + h * H;
            for (d, b) in [
                (&mut q, start),
                (&mut k, start + D),
                (&mut v, start + 2 * D),
            ] {
                d[i * H..(i + 1) * H].copy_from_slice(&qkv[b..b + H]);
            }
        }
        for start in (0..n).step_by(BLOCK) {
            let stop = (start + BLOCK).min(n);
            let block = stop - start;
            let s = &mut scores[..block * n];
            product(&q[start * H..stop * H], &k, H, n, true, s);
            for row in s.chunks_exact_mut(n) {
                for x in row.iter_mut() {
                    *x /= (H as f32).sqrt();
                }
                soft(row);
            }
            product(s, &v, n, H, false, &mut head[..block * H]);
            for i in 0..block {
                let b = (start + i) * D + h * H;
                result[b..b + H].copy_from_slice(&head[i * H..(i + 1) * H]);
            }
        }
    }
    result
}

pub(super) fn run(weights: &[f32], x: &[i64], out: &mut [f32]) {
    let n = x.len() / FEATURES;
    let mut p = Params(weights);
    let words = p.take(4096 * 64);
    let chars = p.take(2048 * 32);
    let mut emb = vec![0.; n * D];
    for (row, f) in emb.chunks_exact_mut(D).zip(x.chunks_exact(FEATURES)) {
        let w = f[0] as usize * 64;
        row[..64].copy_from_slice(&words[w..w + 64]);
        let mut nonzero = 0;
        for &idx in &f[1..] {
            let base = idx as usize * 32;
            nonzero += usize::from(idx != 0);
            for j in 0..32 {
                row[64 + j] += chars[base + j];
            }
        }
        for v in &mut row[64..] {
            *v /= nonzero.max(1) as f32;
        }
    }
    let mut z = p.affine(&emb, D, D);
    drop(emb);
    let mut taps = vec![0.; n * 3 * D];
    for d in [1, 2, 4, 8] {
        taps.fill(0.);
        for i in 0..n {
            for j in 0..3 {
                let pos = i + j * d;
                if pos >= d && pos < n + d {
                    let b = (pos - d) * D;
                    let a = (i * 3 + j) * D;
                    taps[a..a + D].copy_from_slice(&z[b..b + D]);
                }
            }
        }
        let conv = p.affine(&taps, 3 * D, D);
        for (v, y) in z.iter_mut().zip(conv) {
            *v += gelu(y);
        }
        p.norm(&mut z);
    }
    drop(taps);
    let attn = attention(&p.affine(&z, D, 3 * D), n);
    for (v, y) in z.iter_mut().zip(p.affine(&attn, D, D)) {
        *v += y;
    }
    p.norm(&mut z);
    let mut ff = p.affine(&z, D, 2 * D);
    for v in &mut ff {
        *v = gelu(*v);
    }
    for (v, y) in z.iter_mut().zip(p.affine(&ff, 2 * D, D)) {
        *v += y;
    }
    let (hidden, mut heads) = out.split_at_mut(n * D);
    hidden.copy_from_slice(&z);
    if heads.is_empty() {
        return;
    }
    for size in [CLASSES, 2] {
        let (this, tail) = heads.split_at_mut(n * size);
        this.copy_from_slice(&p.affine(&z, D, size));
        for row in this.chunks_exact_mut(size) {
            soft(row);
        }
        heads = tail;
    }
    assert!(p.0.is_empty());
}

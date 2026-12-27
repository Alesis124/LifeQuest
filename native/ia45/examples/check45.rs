//! Optional numeric oracle: pipe verified model fixtures from oracle45.py.
use std::io::{self, Read};

fn floats(input: &mut impl Read, n: usize) -> Vec<f32> {
    let mut raw = vec![0; n * 4];
    input.read_exact(&mut raw).unwrap();
    raw.chunks_exact(4)
        .map(|p| f32::from_le_bytes(p.try_into().unwrap()))
        .collect()
}

fn main() {
    let mut input = io::stdin().lock();
    let mut count = 0;
    let mut worst = 0f32;
    let mut worst_p = 0f32;
    for _ in 0..4 {
        let w = floats(&mut input, lifequest45::WEIGHTS);
        loop {
            let mut size = [0; 4];
            input.read_exact(&mut size).unwrap();
            let n = u32::from_le_bytes(size) as usize;
            if n == 0 {
                break;
            }
            assert!(n <= 2048);
            let mut raw = vec![0; 13 * n * 8];
            input.read_exact(&mut raw).unwrap();
            let x: Vec<_> = raw
                .chunks_exact(8)
                .map(|p| i64::from_le_bytes(p.try_into().unwrap()))
                .collect();
            let expected = floats(&mut input, 117 * n);
            let mut got = vec![0.; 117 * n];
            lifequest45::infer(&w, &x, &mut got).unwrap();
            for (i, (a, b)) in got.iter().zip(&expected).enumerate() {
                let diff = (a - b).abs();
                assert!(diff <= 0.0001 + 0.0002 * b.abs(), "mismatch at {} {}", n, i);
                worst = worst.max(diff);
                if i >= 96 * n {
                    worst_p = worst_p.max(diff);
                }
            }
            let labels = |r: &[f32]| {
                r.iter()
                    .enumerate()
                    .fold(0, |i, (j, v)| if *v > r[i] { j } else { i })
            };
            for i in 0..n {
                let s = 96 * n + 19 * i;
                assert_eq!(labels(&got[s..s + 19]), labels(&expected[s..s + 19]));
                let cut = 115 * n + 2 * i + 1;
                assert_eq!(got[cut] > 0.6, expected[cut] > 0.6);
            }
            count += 1;
        }
    }
    assert!(count >= 4);
    println!(
        "{} cases, max delta = {}, probabilities = {}",
        count, worst, worst_p
    );
}

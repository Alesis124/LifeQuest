//! LifeQuest IA 45. Pure CPU inference, with no global model, files or network.
use std::{mem, panic, slice};
mod network;
pub const WEIGHTS: usize = 525365;
pub const WIDTH: usize = 96;
pub const CLASSES: usize = 19;
const FEATURES: usize = 13;
const MAX_TOKENS: usize = 2048;

#[no_mangle]
pub extern "C" fn lq45_abi() -> u32 {
    4501
}

pub fn infer(weights: &[f32], features: &[i64], output: &mut [f32]) -> Result<(), i32> {
    let n = features.len() / FEATURES;
    if weights.len() != WEIGHTS
        || n == 0
        || n > MAX_TOKENS
        || features.len() != n * FEATURES
        || (output.len() != n * WIDTH && output.len() != n * (WIDTH + CLASSES + 2))
    {
        return Err(1);
    }
    if features
        .chunks_exact(FEATURES)
        .any(|x| !(0..4096).contains(&x[0]) || x[1..].iter().any(|g| !(0..2048).contains(g)))
    {
        return Err(2);
    }
    network::run(weights, features, output);
    if !output.iter().all(|v| v.is_finite()) {
        return Err(3);
    }
    Ok(())
}

fn bounds<T>(ptr: *const T, count: usize) -> Option<(usize, usize)> {
    if ptr.is_null() || !ptr.is_aligned() {
        return None;
    }
    let start = ptr as usize;
    Some((
        start,
        start.checked_add(count.checked_mul(mem::size_of::<T>())?)?,
    ))
}

/// # Safety
/// Caller owns valid, aligned, initialized contiguous arrays of the stated
/// lengths until return. Output must be writable and unique. No pointer escapes.
#[no_mangle]
pub unsafe extern "C" fn lq45_infer(
    weights: *const f32,
    nw: usize,
    tokens: *const i64,
    nt: usize,
    out: *mut f32,
    no: usize,
) -> i32 {
    if nw != WEIGHTS || nt == 0 || nt > MAX_TOKENS * FEATURES || nt % FEATURES != 0 {
        return 1;
    }
    let n = nt / FEATURES;
    if no != n * WIDTH && no != n * (WIDTH + CLASSES + 2) {
        return 1;
    }
    let (Some(a), Some(b), Some(c)) = (bounds(weights, nw), bounds(tokens, nt), bounds(out, no))
    else {
        return 1;
    };
    if (a.0 < c.1 && c.0 < a.1) || (b.0 < c.1 && c.0 < b.1) {
        return 1;
    }
    panic::catch_unwind(|| {
        // SAFETY: bounded non-overlapping arrays supplied by caller, see ia45.h.
        let (w, t, o) = unsafe {
            (
                slice::from_raw_parts(weights, nw),
                slice::from_raw_parts(tokens, nt),
                slice::from_raw_parts_mut(out, no),
            )
        };
        infer(w, t, o).err().unwrap_or(0)
    })
    .unwrap_or(4)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn rejects_invalid_buffers_before_access() {
        unsafe {
            assert_eq!(
                lq45_infer(
                    std::ptr::null(),
                    WEIGHTS,
                    std::ptr::null(),
                    13,
                    std::ptr::null_mut(),
                    96
                ),
                1
            )
        }
        let w = vec![0.; WEIGHTS];
        let mut f = [0; 13];
        let mut o = [0.; 96];
        assert_eq!(infer(&w, &f[..12], &mut o), Err(1));
        assert_eq!(infer(&w, &f, &mut o[..95]), Err(1));
        assert_eq!(infer(&w, &vec![0; (MAX_TOKENS + 1) * 13], &mut o), Err(1));
        f[0] = -1;
        assert_eq!(infer(&w, &f, &mut o), Err(2));
        f[0] = 1;
        f[4] = 2048;
        assert_eq!(infer(&w, &f, &mut o), Err(2));
    }
    #[test]
    fn zeros_and_nan() {
        let mut w = vec![0.; WEIGHTS];
        let mut out = vec![0.; 65 * 117];
        let x = vec![0; 65 * 13];
        infer(&w, &x, &mut out).unwrap();
        assert!(out[..65 * 96].iter().all(|v| *v == 0.));
        assert!(out[65 * 96..65 * 115].iter().all(|v| *v == 1. / 19.));
        assert!(out[65 * 115..].iter().all(|v| *v == 0.5));
        w[0] = f32::NAN;
        assert_eq!(infer(&w, &x, &mut out), Err(3));
    }
    #[test]
    fn disallow_aliasing() {
        let mut w = vec![0.; WEIGHTS];
        let t = [0; 13];
        unsafe {
            assert_eq!(
                lq45_infer(w.as_ptr(), WEIGHTS, t.as_ptr(), 13, w.as_mut_ptr(), 96),
                1
            );
        }
    }
}

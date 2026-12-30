//! Convert the stock GEVP static sag to the ride-frequency convention used by Shift.
//! Assumes a linear spring under static load. Excludes anti-roll coupling and upgrades.
use std::{env, f64::consts::TAU, fs, process::ExitCode};

fn setting(source: &str, key: &str) -> Result<f64, String> {
    let mut values = source.lines().filter_map(|line| {
        let (name, value) = line.split('#').next()?.split_once('=')?;
        (name.trim() == key).then_some(value.trim())
    });
    let raw = values.next().ok_or_else(|| format!("Missing {key}"))?;
    if values.next().is_some() {
        return Err(format!("Multiple assignments for {key}"));
    }
    raw.parse::<f64>().ok().filter(|v| v.is_finite() && *v > 0.0)
        .ok_or_else(|| format!("Expected a positive number for {key}, got {raw}"))
}

fn report() -> Result<(), String> {
    let path = env::args_os().nth(1).ok_or("Supply the path to car_vehicle.gd")?;
    let source = fs::read_to_string(path).map_err(|e| e.to_string())?;
    let defaults = source.split_once("func _configure_gevp_defaults()")
        .ok_or("Missing GEVP defaults")?.1.split("\nfunc ").next().unwrap_or("");
    for axle in ["front", "rear"] {
        let read = |name: &str| setting(defaults, &format!("{axle}_{name}"));
        let length = read("spring_length")?;
        let ratio = read("resting_ratio")?;
        if ratio >= 1.0 {
            return Err(format!("{axle} suspension has no remaining bump travel"));
        }
        let damping = read("damping_ratio")?;
        let sag = length * ratio;
        // GEVP uses 4.9 per wheel on a two-wheel axle. k/m = g / static sag.
        let hz = (9.8 / sag).sqrt() / TAU;
        println!("{axle}: {hz:.2} Hz, sag {:.1} mm, bump travel {:.1} mm, damping setting {damping:.2}",
                 sag * 1000.0, (length - sag) * 1000.0);
    }
    Ok(())
}

fn main() -> ExitCode {
    match report() {
        Ok(()) => ExitCode::SUCCESS,
        Err(message) => { eprintln!("{message}"); ExitCode::FAILURE }
    }
}

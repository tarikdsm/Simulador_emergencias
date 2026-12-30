# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Atmosfera seca. Referência local em Pa, K, m e m/s².
const P0 := 101325.0
const T0 := 288.15
const RHO0 := 1.225
const R := P0 / (RHO0 * T0)
const G := 9.80665
const LAPSE := 0.0065
const LIMIT := 11000.0


static func standard_temperature(h: float) -> float:
	return T0 - LAPSE * clampf(h, -500.0, LIMIT)


static func standard_pressure(h: float) -> float:
	return P0 * pow(1.0 - LAPSE * clampf(h, -500.0, LIMIT) / T0, 5.25588)


static func standard_density(h: float) -> float:
	return RHO0 * pow(1.0 - LAPSE * clampf(h, -500.0, LIMIT) / T0, 4.25588)


static func valid(profile: Dictionary) -> bool:
	if profile.is_empty(): return true
	for key in ["p","t","g","h"]:
		if typeof(profile.get(key)) != TYPE_FLOAT or not is_finite(profile[key]):
			return false
	return profile.p >= 12000.0 and profile.p <= 180000.0 and profile.t >= 180.0 and profile.t <= 370.0 \
		and profile.h >= -500.0 and profile.h <= LIMIT and profile.g >= 0.5 and profile.g <= 25.0


static func temperature(h: float, profile: Dictionary) -> float:
	if profile.is_empty(): return standard_temperature(h)
	# Conservar a fração do gradiente adiabático seco ao variar a gravidade.
	var lapse: float = LAPSE * profile.g / G
	return maxf(150.0, profile.t - lapse * (clampf(h, -500.0, LIMIT) - profile.h))


static func pressure(h: float, profile: Dictionary) -> float:
	if profile.is_empty(): return standard_pressure(h)
	# Equilíbrio hidrostático. Se T chega ao limite, continuar isotérmico.
	var temp := temperature(h,profile)
	var lapse: float = LAPSE * profile.g / G
	var fall: float = maxf(0.0, clampf(h, -500.0, LIMIT) - profile.h - (profile.t - 150.0) / lapse)
	return profile.p * pow(temp / profile.t, profile.g / (R * lapse)) * exp(-profile.g * fall / (R * temp))


static func density(h: float, profile: Dictionary) -> float:
	if profile.is_empty(): return standard_density(h)
	return pressure(h,profile) / (R * temperature(h,profile))


static func sound_speed(temp: float) -> float:
	return sqrt(1.4 * R * temp)


static func viscosity(temp: float) -> float:
	# Lei de Sutherland, viscosidade dinâmica em Pa s.
	return 1.716e-5 * pow(temp / 273.15, 1.5) * 383.55 / (temp + 110.4)

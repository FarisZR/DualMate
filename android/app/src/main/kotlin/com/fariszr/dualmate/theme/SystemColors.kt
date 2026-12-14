package com.fariszr.dualmate.theme

import android.R.color as C
import android.annotation.SuppressLint
import android.os.Build

object SystemColors {
    // MainActivity gates the channel on Android 12. Resource IDs are inlined
    // constants and Android 14 roles are resolved only inside the SDK check.
    @SuppressLint("InlinedApi")
    fun read(sdk: Int, color: (Int) -> Int): Map<String, Any> = buildMap {
        // Material tones 0, 10, ..., 90, 95, 99, 100, darkest first.
        fun tones(vararg ids: Int) = ids.map(color)
        put("primary", tones(
            C.system_accent1_1000, C.system_accent1_900, C.system_accent1_800, C.system_accent1_700,
            C.system_accent1_600, C.system_accent1_500, C.system_accent1_400, C.system_accent1_300,
            C.system_accent1_200, C.system_accent1_100, C.system_accent1_50, C.system_accent1_10,
            C.system_accent1_0,
        ))
        put("secondary", tones(
            C.system_accent2_1000, C.system_accent2_900, C.system_accent2_800, C.system_accent2_700,
            C.system_accent2_600, C.system_accent2_500, C.system_accent2_400, C.system_accent2_300,
            C.system_accent2_200, C.system_accent2_100, C.system_accent2_50, C.system_accent2_10,
            C.system_accent2_0,
        ))
        put("tertiary", tones(
            C.system_accent3_1000, C.system_accent3_900, C.system_accent3_800, C.system_accent3_700,
            C.system_accent3_600, C.system_accent3_500, C.system_accent3_400, C.system_accent3_300,
            C.system_accent3_200, C.system_accent3_100, C.system_accent3_50, C.system_accent3_10,
            C.system_accent3_0,
        ))
        put("neutral", tones(
            C.system_neutral1_1000, C.system_neutral1_900, C.system_neutral1_800, C.system_neutral1_700,
            C.system_neutral1_600, C.system_neutral1_500, C.system_neutral1_400, C.system_neutral1_300,
            C.system_neutral1_200, C.system_neutral1_100, C.system_neutral1_50, C.system_neutral1_10,
            C.system_neutral1_0,
        ))
        put("neutralVariant", tones(
            C.system_neutral2_1000, C.system_neutral2_900, C.system_neutral2_800, C.system_neutral2_700,
            C.system_neutral2_600, C.system_neutral2_500, C.system_neutral2_400, C.system_neutral2_300,
            C.system_neutral2_200, C.system_neutral2_100, C.system_neutral2_50, C.system_neutral2_10,
            C.system_neutral2_0,
        ))

        if (sdk >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val light = mutableMapOf<String, Int>()
            val dark = mutableMapOf<String, Int>()
            fun role(name: String, day: Int, night: Int = day) {
                light[name] = color(day)
                dark[name] = if (day == night) light.getValue(name) else color(night)
            }

            role("primary", C.system_primary_light, C.system_primary_dark)
            role("on_primary", C.system_on_primary_light, C.system_on_primary_dark)
            role("primary_container", C.system_primary_container_light, C.system_primary_container_dark)
            role("on_primary_container", C.system_on_primary_container_light, C.system_on_primary_container_dark)
            role("secondary", C.system_secondary_light, C.system_secondary_dark)
            role("on_secondary", C.system_on_secondary_light, C.system_on_secondary_dark)
            role("secondary_container", C.system_secondary_container_light, C.system_secondary_container_dark)
            role("on_secondary_container", C.system_on_secondary_container_light, C.system_on_secondary_container_dark)
            role("tertiary", C.system_tertiary_light, C.system_tertiary_dark)
            role("on_tertiary", C.system_on_tertiary_light, C.system_on_tertiary_dark)
            role("tertiary_container", C.system_tertiary_container_light, C.system_tertiary_container_dark)
            role("on_tertiary_container", C.system_on_tertiary_container_light, C.system_on_tertiary_container_dark)
            role("error", C.system_error_light, C.system_error_dark)
            role("on_error", C.system_on_error_light, C.system_on_error_dark)
            role("error_container", C.system_error_container_light, C.system_error_container_dark)
            role("on_error_container", C.system_on_error_container_light, C.system_on_error_container_dark)
            role("surface", C.system_surface_light, C.system_surface_dark)
            role("on_surface", C.system_on_surface_light, C.system_on_surface_dark)
            role("on_surface_variant", C.system_on_surface_variant_light, C.system_on_surface_variant_dark)
            role("surface_dim", C.system_surface_dim_light, C.system_surface_dim_dark)
            role("surface_bright", C.system_surface_bright_light, C.system_surface_bright_dark)
            role("surface_container_lowest", C.system_surface_container_lowest_light, C.system_surface_container_lowest_dark)
            role("surface_container_low", C.system_surface_container_low_light, C.system_surface_container_low_dark)
            role("surface_container", C.system_surface_container_light, C.system_surface_container_dark)
            role("surface_container_high", C.system_surface_container_high_light, C.system_surface_container_high_dark)
            role("surface_container_highest", C.system_surface_container_highest_light, C.system_surface_container_highest_dark)
            role("outline", C.system_outline_light, C.system_outline_dark)
            role("outline_variant", C.system_outline_variant_light, C.system_outline_variant_dark)
            role("primary_fixed", C.system_primary_fixed)
            role("primary_fixed_dim", C.system_primary_fixed_dim)
            role("on_primary_fixed", C.system_on_primary_fixed)
            role("on_primary_fixed_variant", C.system_on_primary_fixed_variant)
            role("secondary_fixed", C.system_secondary_fixed)
            role("secondary_fixed_dim", C.system_secondary_fixed_dim)
            role("on_secondary_fixed", C.system_on_secondary_fixed)
            role("on_secondary_fixed_variant", C.system_on_secondary_fixed_variant)
            role("tertiary_fixed", C.system_tertiary_fixed)
            role("tertiary_fixed_dim", C.system_tertiary_fixed_dim)
            role("on_tertiary_fixed", C.system_on_tertiary_fixed)
            role("on_tertiary_fixed_variant", C.system_on_tertiary_fixed_variant)
            put("light", light)
            put("dark", dark)
        }
    }
}

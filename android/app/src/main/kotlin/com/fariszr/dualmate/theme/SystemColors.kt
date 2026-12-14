package com.fariszr.dualmate.theme

import android.annotation.SuppressLint
import android.content.Context
import android.os.Build
import androidx.annotation.RequiresApi
import android.R.color as C

/**
 * Reads the dynamic color palette Android generated from the user's wallpaper
 * and "Wallpaper & style" choice, so Flutter can use it unchanged.
 *
 * - Android 12+: the five tonal palettes (`system_accent1..3`, `system_neutral1..2`),
 *   ordered by Material tone 0, 10, ..., 90, 95, 99, 100.
 * - Android 14+: also the finished Material 3 color roles for light and dark mode,
 *   which already include the selected style and contrast level.
 */
object SystemColors {
    /** Android shade for each Material tone 0, 10, 20, ..., 90, 95, 99, 100. */
    val ANDROID_SHADES_BY_TONE = intArrayOf(1000, 900, 800, 700, 600, 500, 400, 300, 200, 100, 50, 10, 0)

    /** Resource ids of each palette, in [ANDROID_SHADES_BY_TONE] order. */
    class Palettes(
        val primary: IntArray,
        val secondary: IntArray,
        val tertiary: IntArray,
        val neutral: IntArray,
        val neutralVariant: IntArray,
    )

    /** A Material 3 color role, named like Flutter's `ColorScheme` field. */
    data class Role(val name: String, val light: Int, val dark: Int)

    @RequiresApi(Build.VERSION_CODES.S)
    fun readFromSystem(context: Context): Map<String, Any> {
        val roles = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            android14Roles()
        } else {
            emptyList()
        }
        return read(android12Palettes(), roles) { context.getColor(it) }
    }

    fun read(palettes: Palettes, roles: List<Role>, color: (Int) -> Int): Map<String, Any> {
        fun tones(ids: IntArray) = ids.map(color)
        val result = mutableMapOf<String, Any>(
            "palettes" to mapOf(
                "primary" to tones(palettes.primary),
                "secondary" to tones(palettes.secondary),
                "tertiary" to tones(palettes.tertiary),
                "neutral" to tones(palettes.neutral),
                "neutralVariant" to tones(palettes.neutralVariant),
            ),
        )
        if (roles.isNotEmpty()) {
            result["light"] = roles.associate { it.name to color(it.light) }
            result["dark"] = roles.associate { it.name to color(it.dark) }
        }
        return result
    }

    fun android12Palettes(): Palettes = run {
        Palettes(
            primary = intArrayOf(
                C.system_accent1_1000, C.system_accent1_900, C.system_accent1_800, C.system_accent1_700,
                C.system_accent1_600, C.system_accent1_500, C.system_accent1_400, C.system_accent1_300,
                C.system_accent1_200, C.system_accent1_100, C.system_accent1_50, C.system_accent1_10,
                C.system_accent1_0,
            ),
            secondary = intArrayOf(
                C.system_accent2_1000, C.system_accent2_900, C.system_accent2_800, C.system_accent2_700,
                C.system_accent2_600, C.system_accent2_500, C.system_accent2_400, C.system_accent2_300,
                C.system_accent2_200, C.system_accent2_100, C.system_accent2_50, C.system_accent2_10,
                C.system_accent2_0,
            ),
            tertiary = intArrayOf(
                C.system_accent3_1000, C.system_accent3_900, C.system_accent3_800, C.system_accent3_700,
                C.system_accent3_600, C.system_accent3_500, C.system_accent3_400, C.system_accent3_300,
                C.system_accent3_200, C.system_accent3_100, C.system_accent3_50, C.system_accent3_10,
                C.system_accent3_0,
            ),
            neutral = intArrayOf(
                C.system_neutral1_1000, C.system_neutral1_900, C.system_neutral1_800, C.system_neutral1_700,
                C.system_neutral1_600, C.system_neutral1_500, C.system_neutral1_400, C.system_neutral1_300,
                C.system_neutral1_200, C.system_neutral1_100, C.system_neutral1_50, C.system_neutral1_10,
                C.system_neutral1_0,
            ),
            neutralVariant = intArrayOf(
                C.system_neutral2_1000, C.system_neutral2_900, C.system_neutral2_800, C.system_neutral2_700,
                C.system_neutral2_600, C.system_neutral2_500, C.system_neutral2_400, C.system_neutral2_300,
                C.system_neutral2_200, C.system_neutral2_100, C.system_neutral2_50, C.system_neutral2_10,
                C.system_neutral2_0,
            ),
        )
    }

    // The ids are compile-time constants; readFromSystem only reads them on Android 14+.
    @SuppressLint("InlinedApi")
    fun android14Roles(): List<Role> = run {
        listOf(
            Role("primary", C.system_primary_light, C.system_primary_dark),
            Role("onPrimary", C.system_on_primary_light, C.system_on_primary_dark),
            Role("primaryContainer", C.system_primary_container_light, C.system_primary_container_dark),
            Role("onPrimaryContainer", C.system_on_primary_container_light, C.system_on_primary_container_dark),
            Role("secondary", C.system_secondary_light, C.system_secondary_dark),
            Role("onSecondary", C.system_on_secondary_light, C.system_on_secondary_dark),
            Role("secondaryContainer", C.system_secondary_container_light, C.system_secondary_container_dark),
            Role("onSecondaryContainer", C.system_on_secondary_container_light, C.system_on_secondary_container_dark),
            Role("tertiary", C.system_tertiary_light, C.system_tertiary_dark),
            Role("onTertiary", C.system_on_tertiary_light, C.system_on_tertiary_dark),
            Role("tertiaryContainer", C.system_tertiary_container_light, C.system_tertiary_container_dark),
            Role("onTertiaryContainer", C.system_on_tertiary_container_light, C.system_on_tertiary_container_dark),
            Role("error", C.system_error_light, C.system_error_dark),
            Role("onError", C.system_on_error_light, C.system_on_error_dark),
            Role("errorContainer", C.system_error_container_light, C.system_error_container_dark),
            Role("onErrorContainer", C.system_on_error_container_light, C.system_on_error_container_dark),
            Role("surface", C.system_surface_light, C.system_surface_dark),
            Role("onSurface", C.system_on_surface_light, C.system_on_surface_dark),
            Role("onSurfaceVariant", C.system_on_surface_variant_light, C.system_on_surface_variant_dark),
            Role("surfaceDim", C.system_surface_dim_light, C.system_surface_dim_dark),
            Role("surfaceBright", C.system_surface_bright_light, C.system_surface_bright_dark),
            Role("surfaceContainerLowest", C.system_surface_container_lowest_light, C.system_surface_container_lowest_dark),
            Role("surfaceContainerLow", C.system_surface_container_low_light, C.system_surface_container_low_dark),
            Role("surfaceContainer", C.system_surface_container_light, C.system_surface_container_dark),
            Role("surfaceContainerHigh", C.system_surface_container_high_light, C.system_surface_container_high_dark),
            Role("surfaceContainerHighest", C.system_surface_container_highest_light, C.system_surface_container_highest_dark),
            Role("outline", C.system_outline_light, C.system_outline_dark),
            Role("outlineVariant", C.system_outline_variant_light, C.system_outline_variant_dark),
            // Fixed roles are the same in light and dark mode.
            Role("primaryFixed", C.system_primary_fixed, C.system_primary_fixed),
            Role("primaryFixedDim", C.system_primary_fixed_dim, C.system_primary_fixed_dim),
            Role("onPrimaryFixed", C.system_on_primary_fixed, C.system_on_primary_fixed),
            Role("onPrimaryFixedVariant", C.system_on_primary_fixed_variant, C.system_on_primary_fixed_variant),
            Role("secondaryFixed", C.system_secondary_fixed, C.system_secondary_fixed),
            Role("secondaryFixedDim", C.system_secondary_fixed_dim, C.system_secondary_fixed_dim),
            Role("onSecondaryFixed", C.system_on_secondary_fixed, C.system_on_secondary_fixed),
            Role("onSecondaryFixedVariant", C.system_on_secondary_fixed_variant, C.system_on_secondary_fixed_variant),
            Role("tertiaryFixed", C.system_tertiary_fixed, C.system_tertiary_fixed),
            Role("tertiaryFixedDim", C.system_tertiary_fixed_dim, C.system_tertiary_fixed_dim),
            Role("onTertiaryFixed", C.system_on_tertiary_fixed, C.system_on_tertiary_fixed),
            Role("onTertiaryFixedVariant", C.system_on_tertiary_fixed_variant, C.system_on_tertiary_fixed_variant),
        )
    }
}

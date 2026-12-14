package com.fariszr.dualmate.theme

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SystemColorsTest {
    // Fake resource ids encode the palette shade so the lookup can echo them back.
    private val palettes = SystemColors.Palettes(
        primary = shades(1),
        secondary = shades(2),
        tertiary = shades(3),
        neutral = shades(4),
        neutralVariant = shades(5),
    )

    private fun shades(palette: Int): IntArray =
        SystemColors.ANDROID_SHADES_BY_TONE.map { palette * 10_000 + it }.toIntArray()

    @Test
    fun palettes_areOrderedFromDarkestToLightestTone() {
        // Material tone 0 is Android shade 1000, tone 100 is shade 0.
        assertEquals(
            listOf(1000, 900, 800, 700, 600, 500, 400, 300, 200, 100, 50, 10, 0),
            SystemColors.ANDROID_SHADES_BY_TONE.toList(),
        )

        val result = SystemColors.read(palettes, roles = emptyList()) { it }
        val primary = (result["palettes"] as Map<*, *>)["primary"] as List<*>

        assertEquals(13, primary.size)
        assertEquals(1 * 10_000 + 1000, primary.first())
        assertEquals(1 * 10_000 + 0, primary.last())
        assertEquals(
            setOf("primary", "secondary", "tertiary", "neutral", "neutralVariant"),
            (result["palettes"] as Map<*, *>).keys,
        )
    }

    @Test
    fun withoutRoles_onlyPalettesAreSent() {
        val result = SystemColors.read(palettes, roles = emptyList()) { it }

        assertFalse(result.containsKey("light"))
        assertFalse(result.containsKey("dark"))
    }

    @Test
    fun roles_areSplitByBrightness() {
        val roles = listOf(
            SystemColors.Role("primary", light = 101, dark = 102),
            SystemColors.Role("primaryFixed", light = 201, dark = 201),
        )

        val result = SystemColors.read(palettes, roles) { it }

        assertEquals(mapOf("primary" to 101, "primaryFixed" to 201), result["light"])
        assertEquals(mapOf("primary" to 102, "primaryFixed" to 201), result["dark"])
    }

    @Test
    fun android14Roles_coverEveryMaterialRoleTheSystemExposes() {
        val names = SystemColors.android14Roles().map { it.name }.toSet()

        for (expected in listOf(
            "primary", "onPrimary", "primaryContainer", "onPrimaryContainer",
            "secondary", "tertiary", "error", "errorContainer",
            "surface", "onSurface", "onSurfaceVariant", "surfaceDim", "surfaceBright",
            "surfaceContainerLowest", "surfaceContainerLow", "surfaceContainer",
            "surfaceContainerHigh", "surfaceContainerHighest",
            "outline", "outlineVariant",
            "primaryFixed", "onTertiaryFixedVariant",
        )) {
            assertTrue("missing $expected", expected in names)
        }
        assertEquals(names.size, SystemColors.android14Roles().size)
    }
}

package com.fariszr.dualmate.theme

import android.R.color as C
import org.junit.Assert.assertEquals
import org.junit.Test

class SystemColorsTest {
    @Test
    fun android12ReadsOnlyTheFivePalettesInMaterialToneOrder() {
        val result = SystemColors.read(31) { it }
        assertEquals(setOf("primary", "secondary", "tertiary", "neutral", "neutralVariant"), result.keys)
        result.values.forEach { assertEquals(13, (it as List<*>).size) }
        val primary = result["primary"] as List<*>
        assertEquals(C.system_accent1_1000, primary.first())
        assertEquals(C.system_accent1_600, primary[4])
        assertEquals(C.system_accent1_0, primary.last())
    }

    @Test
    fun android14SeparatesLightAndDarkRolesAndSharesFixedColors() {
        val result = SystemColors.read(34) { it }
        val light = result["light"] as Map<*, *>
        val dark = result["dark"] as Map<*, *>
        assertEquals(40, light.size)
        assertEquals(light.keys, dark.keys)
        assertEquals(C.system_primary_light, light["primary"])
        assertEquals(C.system_surface_container_dark, dark["surface_container"])
        assertEquals(C.system_primary_fixed, light["primary_fixed"])
        assertEquals(light["primary_fixed"], dark["primary_fixed"])
    }
}

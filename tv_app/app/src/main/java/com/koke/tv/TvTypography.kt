package com.koke.tv

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.sp

/** App-owned text uses the bundled Kanit faces and Android's glyph fallback. */
internal object TvTypography {
    val fontFamily = FontFamily(
        Font(R.font.kanit_regular, FontWeight.Normal),
        Font(R.font.kanit_medium, FontWeight.Medium),
        Font(R.font.kanit_semibold, FontWeight.SemiBold),
        Font(R.font.kanit_bold, FontWeight.Bold),
    )

    fun style(
        size: Int,
        color: Color,
        weight: FontWeight = FontWeight.Normal,
        lineHeight: TextUnit = TextUnit.Unspecified,
        letterSpacing: TextUnit = TextUnit.Unspecified,
    ) = TextStyle(
        color = color,
        fontFamily = fontFamily,
        fontSize = size.sp,
        fontWeight = weight,
        lineHeight = lineHeight,
        letterSpacing = letterSpacing,
    )
}

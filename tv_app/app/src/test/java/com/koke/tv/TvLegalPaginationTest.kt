package com.koke.tv

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TvLegalPaginationTest {
    @Test fun headingMovesWithTheFirstLineOfItsParagraph() {
        val blocks = listOf(TvLegalPageBlock(120, false), TvLegalPageBlock(20, true),
            TvLegalPageBlock(160, false))
        val pages = checkNotNull(tvLegalPages(blocks, 105, 5, measure(40, 25)))
        assertEquals(listOf(0), pages.first().map { it.blockIndex })
        assertEquals(listOf(1, 2), pages[1].map { it.blockIndex })
    }

    @Test fun slicesCoverEveryCharacterAndFitTelevisionPageBudgets() {
        val sections = listOf("One long paragraph ".repeat(55), "Section heading",
            "A second long paragraph ".repeat(43), "Another heading", "Last paragraph ".repeat(31))
        val blocks = sections.mapIndexed { index, text -> TvLegalPageBlock(text.length, index % 2 == 1) }
        val sizes = listOf(Triple(1280, 720, 2f), Triple(1920, 1080, 2f), Triple(3840, 2160, 3f))
        for ((width, height, density) in sizes) {
            for (fontScale in listOf(1f, 1.5f, 2f)) {
                val columns = (width * 0.88f / (10 * density * fontScale)).toInt()
                val linePx = (28 * density * fontScale).toInt()
                val gap = (14 * density).toInt()
                val viewport = (height * 0.54f).toInt()
                val measure = measure(columns, linePx)
                val pages = checkNotNull(tvLegalPages(blocks, viewport, gap, measure))
                val slices = pages.flatten()
                for ((index, source) in sections.withIndex()) {
                    val restored = slices.filter { it.blockIndex == index }
                        .joinToString("") { source.substring(it.start, it.end) }
                    assertEquals(source, restored)
                }
                pages.forEach { parts ->
                    val heightUsed = parts.sumOf { measure(it.blockIndex, it.start, it.end).last().bottomPx } +
                        (parts.size - 1) * gap
                    assertTrue(heightUsed <= viewport)
                    parts.forEachIndexed { index, part ->
                        if (blocks[part.blockIndex].heading) {
                            assertEquals(part.blockIndex + 1, parts.getOrNull(index + 1)?.blockIndex)
                        }
                    }
                }
            }
        }
    }

    @Test fun returnsNoLayoutWhenEvenOneLineCannotFit() {
        assertNull(tvLegalPages(listOf(TvLegalPageBlock(20, false)), 24, 0, measure(40, 25)))
    }

    private fun measure(columns: Int, linePx: Int): (Int, Int, Int) -> List<TvLegalPageLine> =
        { _, start, end ->
            (start until end step columns).mapIndexed { line, offset ->
                TvLegalPageLine(minOf(end, offset + columns), (line + 1) * linePx)
            }
        }
}

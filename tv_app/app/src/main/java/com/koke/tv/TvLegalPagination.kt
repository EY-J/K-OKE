package com.koke.tv

internal data class TvLegalPageBlock(val length: Int, val heading: Boolean)
internal data class TvLegalPageLine(val end: Int, val bottomPx: Int)
internal data class TvLegalPagePart(val blockIndex: Int, val start: Int, val end: Int)

/**
 * Packs measured text into pages. Offsets are in the original annotated block,
 * so rendering each slice preserves its text, formatting and link annotations.
 */
internal fun tvLegalPages(
    blocks: List<TvLegalPageBlock>,
    pageHeightPx: Int,
    gapPx: Int,
    measure: (blockIndex: Int, start: Int, end: Int) -> List<TvLegalPageLine>,
): List<List<TvLegalPagePart>>? {
    if (pageHeightPx <= 0) return null
    val pages = mutableListOf<List<TvLegalPagePart>>()
    var page = mutableListOf<TvLegalPagePart>()
    var used = 0

    fun finishPage() {
        pages.add(page)
        page = mutableListOf()
        used = 0
    }

    for ((index, block) in blocks.withIndex()) {
        if (block.heading) {
            // Keep consecutive headings and the first line of their body together.
            var following = index
            var minimum = 0
            while (following < blocks.size && blocks[following].heading) {
                minimum += measure(following, 0, blocks[following].length).last().bottomPx
                following++
                if (following < blocks.size) minimum += gapPx
            }
            if (following < blocks.size) {
                val firstLine = measure(following, 0, blocks[following].length).first()
                minimum += measure(following, 0, firstLine.end).last().bottomPx
            }
            if (minimum > pageHeightPx) return null
            if (page.isNotEmpty() && used + gapPx + minimum > pageHeightPx) finishPage()
        }

        var start = 0
        while (start < block.length) {
            val gap = if (page.isEmpty()) 0 else gapPx
            val remaining = pageHeightPx - used - gap
            val lines = measure(index, start, block.length)
            var lastLine = lines.indexOfLast { it.bottomPx <= remaining }
            var end = block.length
            var height = lines.last().bottomPx
            // Start a new page for a paragraph that fits intact, except when
            // the current page ends with its section heading.
            if (start == 0 && height > remaining && height <= pageHeightPx &&
                page.isNotEmpty() && !blocks[page.last().blockIndex].heading && !block.heading) {
                finishPage()
                continue
            }
            // Measure the slice too: text shaping at a new paragraph end may
            // differ from an intermediate line in the complete paragraph.
            while (lastLine >= 0 && height > remaining && !block.heading) {
                end = lines[lastLine].end
                height = measure(index, start, end).last().bottomPx
                if (height > remaining) lastLine--
            }
            if (lastLine < 0 || height > remaining) {
                if (page.isEmpty()) return null
                finishPage()
                continue
            }
            page.add(TvLegalPagePart(index, start, end))
            used += gap + height
            start = end
            if (start < block.length) finishPage()
        }
    }
    if (page.isNotEmpty()) finishPage()
    return pages
}

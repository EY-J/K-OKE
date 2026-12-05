package com.koke.tv

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class TvStageUiPresentationTest {
    private fun song(id: String) = TvQueueEntry(id, "video-id-$id", "Song $id",
        "Artist $id", "Karaoke channel", "participant", "Phone", 1L)

    @Test fun singerLabelUsesOnlyExplicitCurrentMetadataAndChangesWithSong() {
        fun snapshot(entry: TvQueueEntry?) =
            TvPlaybackSnapshot(1, if (entry == null) null else "playback-1",
                entry, if (entry == null) "idle" else "playing", 0, 0)
        assertEquals("SINGING: Alex", stageSingerLabel(snapshot(song("1").copy(singerName = " Alex "))))
        assertEquals("SINGING: Jamie", stageSingerLabel(snapshot(song("2").copy(singerName = "Jamie"))))
        assertEquals(null, stageSingerLabel(snapshot(song("1"))))
        assertEquals(null, stageSingerLabel(snapshot(null)))
        assertEquals(null, stageSingerLabel(snapshot(song("1").copy(singerName = "  "))))
    }

    @Test fun recoveryControlsRequireFailedCurrentPlaybackIdentity() {
        val song = song("1")
        assertTrue(stageRecoveryAvailable(TvPlaybackSnapshot(1, "playback-1", song,
            "error", 0, 0)))
        assertEquals(false, stageRecoveryAvailable(TvPlaybackSnapshot(1, "playback-1", song,
            "loading", 0, 0)))
        assertEquals(false, stageRecoveryAvailable(TvPlaybackSnapshot(1, null, song,
            "error", 0, 0)))
    }

    @Test fun videoFrameFitsWithoutCroppingAtTvAspectRatios() {
        val hd = fittedStageFrame(1280f, 720f)
        assertEquals(1280f, hd.width, .01f)
        assertEquals(720f, hd.height, .01f)
        val standard = fittedStageFrame(1920f, 1080f)
        assertEquals(1920f, standard.width, .01f)
        assertEquals(1080f, standard.height, .01f)
        val narrow = fittedStageFrame(1024f, 768f)
        assertEquals(1024f, narrow.width, .01f)
        assertEquals(576f, narrow.height, .01f)
        val wide = fittedStageFrame(2560f, 1080f)
        assertEquals(1920f, wide.width, .01f)
        assertEquals(1080f, wide.height, .01f)
        val uhd = fittedStageFrame(3840f, 2160f)
        assertEquals(3840f, uhd.width, .01f)
        assertEquals(2160f, uhd.height, .01f)
    }

    @Test fun overlayUsesFirstThreeAuthoritativeEntriesAndRefreshesOnChange() {
        val upcoming = listOf(song("1"), song("2"), song("3"), song("4"))
        assertEquals(listOf("1", "2", "3"), stageQueueRows(upcoming).map { it.id })
        assertEquals(listOf("Artist 1", "Artist 2", "Artist 3"),
            stageQueueRows(upcoming).map { it.artist })
        assertTrue(stageQueueRows(emptyList()).isEmpty())
        val key = stageQueueChangeKey("playback-1", upcoming)
        assertEquals(key, stageQueueChangeKey("playback-1", upcoming.toList()))
        assertNotEquals(key, stageQueueChangeKey("playback-2", upcoming))
        assertNotEquals(key, stageQueueChangeKey("playback-1", upcoming.drop(1)))
        assertNotEquals(key, stageQueueChangeKey("playback-1", upcoming.reversed()))
        assertNotEquals(key, stageQueueChangeKey("playback-1", upcoming + song("5")))
        assertNotEquals(key, stageQueueChangeKey("playback-1",
            listOf(upcoming.first().copy(channel = "Another channel")) + upcoming.drop(1)))
    }

    @Test fun queueDisplayRemovesVideoLabelsWithoutInventingAnArtist() {
        val raw = TvQueueEntry("entry", "video-id", "I Finally Found Someone (Karaoke Version) | Sing King",
            "", "Sing King", "participant", "Phone", 1L)
        assertEquals(TvStageQueueRow("entry", "I Finally Found Someone", null),
            stageQueueRows(listOf(raw)).single())
        assertEquals("Araw't Gabi", cleanStageSongTitle(
            "Araw't Gabi [With Lyrics] (Original Key) - Backing Vocals"))
        assertEquals("Instrumental Love", cleanStageSongTitle("Instrumental Love"))
        assertEquals("I Finally Found Someone", cleanStageSongTitle(
            "I Finally Found Someone - Sing King", "Sing King"))
        assertEquals("I Finally Found Someone", cleanStageSongTitle(
            "I Finally Found Someone Karaoke Version"))
        assertEquals("Zombie - The Cranberries", cleanStageSongTitle(
            "Zombie - The Cranberries (Karaoke Version)"))
        assertEquals(null, stageQueueRows(listOf(raw.copy(artist = "Sing King"))).single().artist)
    }

    @Test fun artistFirstVideoTitlesUseSeparateDisplayFields() {
        val titles = listOf(
            "A-Ha - Take On Me",
            "A-Ha - Take On Me with Lyrics On Screen",
            "A-Ha - Take On Me (Karaoke Version)",
            "A-Ha - Take On Me (Karaoke Version) | Sing King",
        )
        titles.forEach { title ->
            assertEquals("Take On Me" to "a-ha",
                stageSongDisplay(title, "", "Sing King"))
        }
        assertEquals("Take On Me" to "a-ha",
            stageSongDisplay("Take On Me - a-ha (Original Key)", "a-ha", "Sing King"))
        assertEquals("Take On Me" to "a-ha",
            stageSongDisplay("a-ha - Take On Me - Official Karaoke", "a-ha", "Sing King"))
        assertEquals("10,000 Promises" to "Backstreet Boys",
            stageSongDisplay("Backstreet Boys - 10,000 Promises (Karaoke Version)",
                "", "Sing King"))
    }

    @Test fun ambiguousVideoTitlesRemainTitleOnlyAndQueueDataIsUntouched() {
        val entry = song("ambiguous").copy(title = "Zombie - The Cranberries (Karaoke Version)",
            artist = "", channel = "Karaoke provider")
        assertEquals(TvStageQueueRow("ambiguous", "Zombie - The Cranberries", null),
            stageQueueRows(listOf(entry)).single())
        assertEquals("Zombie - The Cranberries (Karaoke Version)", entry.title)
        assertEquals("Bohemian Rhapsody - Queen" to null,
            stageSongDisplay("Bohemian Rhapsody - Queen", "", "Karaoke provider"))
        assertEquals("Sing King - Take On Me" to null,
            stageSongDisplay("Sing King - Take On Me", "", "Sing King"))
        assertEquals("Instrumental Love", cleanStageSongTitle("Instrumental Love"))
        assertEquals("Karaoke Night", cleanStageSongTitle("Karaoke Night"))
        assertEquals("I Love Karaoke", cleanStageSongTitle("I Love Karaoke"))
        assertEquals("Take On Me", cleanStageSongTitle(
            "Take On Me (Official Karaoke) - Sing King", "Sing King"))
    }
}

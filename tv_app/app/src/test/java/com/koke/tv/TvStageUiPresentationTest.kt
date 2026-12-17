package com.koke.tv

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class TvStageUiPresentationTest {
    private fun song(id: String) = TvQueueEntry(id, "video-id-$id", "Song $id",
        "Artist $id", "Karaoke channel", "participant", "Phone", 1L)

    @Test fun recoveryControlsRequireFailedCurrentPlaybackIdentity() {
        val song = song("1")
        assertTrue(stageRecoveryAvailable(TvPlaybackSnapshot(1, "playback-1", song,
            "error", 0, 0)))
        assertEquals(false, stageRecoveryAvailable(TvPlaybackSnapshot(1, "playback-1", song,
            "loading", 0, 0)))
        assertEquals(false, stageRecoveryAvailable(TvPlaybackSnapshot(1, null, song,
            "error", 0, 0)))
    }

    @Test fun queueAndRecoveryReplaceThePlayerSurface() {
        val current = song("1")
        val playing = TvPlaybackSnapshot(1, "playback-1", current, "playing", 0, 0)
        val failed = playing.copy(status = "error")
        assertEquals(TvStageSurface.PLAYER,
            tvStageSurface(TvStageSurface.PLAYER, playing))
        assertEquals(TvStageSurface.QUEUE,
            tvStageSurface(TvStageSurface.QUEUE, playing))
        assertEquals(TvStageSurface.LEGAL,
            tvStageSurface(TvStageSurface.LEGAL, playing))
        assertEquals(TvStageSurface.RECOVERY,
            tvStageSurface(TvStageSurface.PLAYER, failed))
    }

    @Test fun videoFrameFillsWideStageAndFitsOtherRatiosWithoutDistortion() {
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
        assertEquals(16f / 9f, narrow.width / narrow.height, .01f)
        assertEquals(16f / 9f, wide.width / wide.height, .01f)
    }

    @Test fun queueDisplayRemovesVideoLabelsWithoutInventingAnArtist() {
        val raw = TvQueueEntry("entry", "video-id", "I Finally Found Someone (Karaoke Version) | Sing King",
            "", "Sing King", "participant", "Phone", 1L)
        assertEquals("I Finally Found Someone", stageSongDisplay(raw.title, raw.artist, raw.channel).first)
        assertEquals("Araw't Gabi", cleanStageSongTitle(
            "Araw't Gabi [With Lyrics] (Original Key) - Backing Vocals"))
        assertEquals("Instrumental Love", cleanStageSongTitle("Instrumental Love"))
        assertEquals("I Finally Found Someone", cleanStageSongTitle(
            "I Finally Found Someone - Sing King", "Sing King"))
        assertEquals("I Finally Found Someone", cleanStageSongTitle(
            "I Finally Found Someone Karaoke Version"))
        assertEquals("Zombie - The Cranberries", cleanStageSongTitle(
            "Zombie - The Cranberries (Karaoke Version)"))
        assertEquals("I Finally Found Someone", stageSongDisplay(raw.title, "Sing King", raw.channel).first)
        assertEquals("The End Of The World", cleanStageSongTitle(
            "The End Of The World (Official Karaoke Video)"))
        assertEquals("The End Of The World", cleanStageSongTitle(
            "The End Of The World - HD Karaoke"))
        assertEquals("The End Of The World", cleanStageSongTitle(
            "The End Of The World [Lyrics Video]"))
        assertEquals("The End Of The World", cleanStageSongTitle("The End Of The World"))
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
        assertEquals("Zombie - The Cranberries",
            stageSongDisplay(entry.title, entry.artist, entry.channel).first)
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

    @Test fun confirmedPairsAndLongVideoLabelsUseTitleThenArtistWithoutMutatingQueue() {
        val cases = listOf(
            Triple("Europe - The Final Countdown KARAOKE", "Europe",
                "The Final Countdown"),
            Triple("A-Ha - Take On Me (Official Karaoke Instrumental) | SongJam", "a-ha",
                "Take On Me"),
            Triple("Bad Romance - Lady Gaga (Karaoke Songs With Lyrics - Original Key)",
                "Lady Gaga", "Bad Romance"),
            Triple("Lady Gaga - Bad Romance (Karaoke Version)", "Lady Gaga", "Bad Romance"),
        )
        cases.forEach { (raw, artist, expectedTitle) ->
            val entry = song("case").copy(title = raw, artist = "")
            assertEquals(expectedTitle to artist,
                stageSongDisplay(entry.title, entry.artist, "SongJam"))
            assertEquals(raw, entry.title)
            assertEquals("video-id-case", entry.videoId)
        }
        assertEquals("Unknown Singer - Mystery Song" to null,
            stageSongDisplay("Unknown Singer - Mystery Song", "", "Provider"))
    }

}

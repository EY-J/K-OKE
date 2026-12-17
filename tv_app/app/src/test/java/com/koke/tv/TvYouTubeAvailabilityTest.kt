package com.koke.tv

import org.junit.Assert.*
import org.junit.Test

class TvYouTubeAvailabilityTest {
    private val id = "aS2mCY0o12k"
    private fun response(privacy: String = "public", upload: String = "processed",
        embeddable: Boolean = true, restriction: String = "", madeForKids: String = "false") =
        """{"items":[{"id":"$id","status":{"privacyStatus":"$privacy","uploadStatus":"$upload","embeddable":$embeddable,"madeForKids":$madeForKids},"contentDetails":{$restriction}}]}"""

    @Test fun structuredApiReasonIsBoundedAndCredentialFree() {
        val denied = """{"error":{"status":"PERMISSION_DENIED","errors":[{"reason":"forbidden"}],"details":[{"reason":"ACCESS_DENIED"}]}}"""
        assertEquals("ACCESS_DENIED", TvYouTubeApiError.reason(denied))
        assertEquals("SERVICE_DISABLED", TvYouTubeApiError.reason(
            """{"error":{"details":[{"reason":"SERVICE_DISABLED"}]}}"""))
        assertEquals("unknown", TvYouTubeApiError.reason("<html>error</html>"))
        assertEquals("unknown", TvYouTubeApiError.reason(
            """{"error":{"details":[{"reason":"key=secret-value"}]}}"""))
    }

    @Test fun independentSnippetIsRequiredForOpenKaraoke() {
        assertNull(TvYouTubeAvailabilityParser.parseOpenVideo(response(), id, 100L))
        val verified = response().replace("\"contentDetails\"", "\"snippet\":{\"title\":\"Take On Me Karaoke\",\"channelTitle\":\"Verified Channel\"},\"contentDetails\"")
        assertEquals("Take On Me Karaoke",
            TvYouTubeAvailabilityParser.parseOpenVideo(verified, id, 100L)?.title)
        assertNull(TvYouTubeAvailabilityParser.parseOpenVideo(
            verified.replace("Take On Me Karaoke", "Take On Me Official Music Video"), id, 100L))
        assertNull(TvYouTubeAvailabilityParser.parseOpenVideo(
            verified.replace("\"public\"", "\"private\""), id, 100L))
    }

    @Test fun publicProcessedEmbeddableVideoPasses() {
        assertEquals(id, TvYouTubeAvailabilityParser.parse(response(), id, "PH", 100L)?.videoId)
    }

    @Test fun madeForKidsAndUnknownDesignationCannotReachQueueOrPlayer() {
        val eligible = response().replace("\"contentDetails\"",
            "\"snippet\":{\"title\":\"Take On Me Karaoke\",\"channelTitle\":\"Channel\"},\"contentDetails\"")
        assertNotNull(TvYouTubeAvailabilityParser.parseOpenVideo(eligible, id, 100L))
        for (designation in listOf("true", "null", "\"false\"")) {
            assertNull(TvYouTubeAvailabilityParser.parse(response(madeForKids = designation), id, "PH", 100L))
            assertNull(TvYouTubeAvailabilityParser.parseOpenVideo(
                eligible.replace("\"madeForKids\":false", "\"madeForKids\":$designation"), id, 100L))
        }
        val missing = eligible.replace(",\"madeForKids\":false", "")
        assertNull(TvYouTubeAvailabilityParser.parse(missing, id, "PH", 100L))
        assertNull(TvYouTubeAvailabilityParser.parseOpenVideo(missing, id, 100L))
    }

    @Test fun missingPrivateProcessingAndNonEmbeddableFailClosed() {
        assertNull(TvYouTubeAvailabilityParser.parse("""{"items":[]}""", id, "PH", 100L))
        assertNull(TvYouTubeAvailabilityParser.parse(response(privacy = "private"), id, "PH", 100L))
        assertNull(TvYouTubeAvailabilityParser.parse(response(upload = "uploaded"), id, "PH", 100L))
        assertNull(TvYouTubeAvailabilityParser.parse(response(embeddable = false), id, "PH", 100L))
        assertNull(TvYouTubeAvailabilityParser.parse(response(), "zF0fItihuAo", "PH", 100L))
    }

    @Test fun regionalRestrictionsFailClosed() {
        assertNull(TvYouTubeAvailabilityParser.parse(
            response(restriction = "\"regionRestriction\":{\"blocked\":[\"PH\"]}"), id, "PH", 100L))
        assertNull(TvYouTubeAvailabilityParser.parse(
            response(restriction = "\"regionRestriction\":{\"allowed\":[\"US\"]}"), id, "PH", 100L))
        assertNotNull(TvYouTubeAvailabilityParser.parse(
            response(restriction = "\"regionRestriction\":{\"allowed\":[\"PH\"]}"), id, "PH", 100L))
        assertNull(TvYouTubeAvailabilityParser.parse(
            response(restriction = "\"regionRestriction\":{\"allowed\":[\"PH\"]}"), id, "", 100L))
    }
}

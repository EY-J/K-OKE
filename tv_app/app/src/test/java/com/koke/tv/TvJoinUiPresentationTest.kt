package com.koke.tv

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import com.google.zxing.BinaryBitmap
import com.google.zxing.RGBLuminanceSource
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader

class TvJoinUiPresentationTest {
    @Test fun joinLayoutFitsHdFullHdAndCapsUhdGrowth() {
        val hdAtTwoX = tvJoinLayout(640f, 360f)
        assertTrue(hdAtTwoX.compact)
        assertTrue(hdAtTwoX.shortHeight)
        assertEquals(130f, hdAtTwoX.qrSizeDp, .01f)
        assertEquals(11, hdAtTwoX.actionTextSp)
        assertTrue(hdAtTwoX.qrSizeDp + 76f < 230f) // heading, padding, QR fit the short card

        val fullHdAtTwoX = tvJoinLayout(960f, 540f)
        assertEquals(960f, fullHdAtTwoX.widthDp, .01f)
        assertFalse(fullHdAtTwoX.shortHeight)
        assertEquals(238f, fullHdAtTwoX.qrSizeDp, .01f)
        assertEquals(14, fullHdAtTwoX.actionTextSp)

        val uhdAtTwoX = tvJoinLayout(1920f, 1080f)
        assertEquals(1440f, uhdAtTwoX.widthDp, .01f)
        assertEquals(900f, uhdAtTwoX.heightDp, .01f)
        assertEquals(238f, uhdAtTwoX.qrSizeDp, .01f)

        val narrow = tvJoinLayout(512f, 384f)
        assertTrue(narrow.qrSizeDp <= 123f)
    }

    @Test fun guideFitsCompactColumnIncludingTheReopenAction() {
        // 2x viewport constraints after reserving the existing header and footer.
        for (canReopen in listOf(false, true)) {
            val hd = tvJoinGuideLayout(206f, compact = true, canReopen = canReopen)
            assertEquals(canReopen, hd.inlineReopen)
            assertTrue(206f - hd.phonesHeightDp - hd.actionHeightDp - 2 * hd.gapDp >= 108f)
        }

        val fullHd = tvJoinGuideLayout(352f, compact = false, canReopen = true)
        assertFalse(fullHd.inlineReopen)
        assertEquals(94f, fullHd.phonesHeightDp, .01f)
        assertEquals(46f, fullHd.actionHeightDp, .01f)
        assertTrue(352f - fullHd.phonesHeightDp - fullHd.actionHeightDp - 42f - 3 * fullHd.gapDp >= 125f)
    }

    private fun invitation(expiry: Long, id: String = "fresh") = JSONObject()
        .put("type", "session.invitation")
        .put("invitation_id", id)
        .put("expires_at_ms", expiry).toString()

    private fun view(
        qr: String = invitation(1_600_000L),
        pin: String = "493821",
        open: Boolean = true,
        ids: List<String> = emptyList(),
        source: String = "no media",
        state: String = "idle",
        upcoming: Int = 0,
        now: Long = 1_000_000L,
    ) = tvJoinUiPresentation(qr, pin, open, ids, source, state, upcoming, now)

    @Test fun liveQrAndPinAreProjectedWithoutSubstitution() {
        val qr = invitation(1_600_000L)
        val first = view(qr = qr)
        assertEquals(qr, first.qrPayload)
        assertEquals("493821", first.pinLabel)
        assertEquals("QR expires in 10:00", first.expiryLabel)
        assertEquals("QR expires in 9:59", view(qr = qr, now = 1_001_001L).expiryLabel)
        assertEquals("QR expires in 0:01", view(qr = qr, now = 1_599_999L).expiryLabel)
        assertEquals("QR expired · select New invitation", view(qr = qr, now = 1_600_000L).expiryLabel)
        assertEquals("QR expires in 10:00",
            view(qr = invitation(1_601_000L, "rotated"), now = 1_001_000L).expiryLabel)
    }

    @Test fun closedSessionOrInvalidPinDoesNotDisplayCredentials() {
        val closed = view(open = false)
        assertEquals("", closed.qrPayload)
        assertEquals("Session closed", closed.pinLabel)
        assertEquals("Open a shared session to show a QR", closed.expiryLabel)
        assertEquals("PIN unavailable", view(pin = "broken").pinLabel)
        val listenerUnavailable = view(qr = "")
        assertEquals("PIN unavailable", listenerUnavailable.pinLabel)
        assertEquals("QR unavailable · check secure TV connection", listenerUnavailable.expiryLabel)
        assertNull(tvJoinQrMatrix(listenerUnavailable.qrPayload))
    }

    @Test fun joinSkeletonIsLimitedToInitialOpenSessionWithoutInvitation() {
        fun projection(qr: String, open: Boolean, initializing: Boolean) =
            tvJoinUiPresentation(qr, "493821", open, emptyList(),
                "no media", "idle", 0, 1_000_000L, initializing)

        assertTrue(projection("", true, true).showSkeleton)
        assertFalse(projection(invitation(1_600_000L), true, true).showSkeleton)
        assertFalse(projection("", false, true).showSkeleton)
        val failed = projection("", true, false)
        assertFalse(failed.showSkeleton)
        assertEquals("PIN unavailable", failed.pinLabel)
        assertFalse(projection(invitation(1_600_000L), true, false).showSkeleton)
    }
    @Test fun activeInvitationProducesVisibleDecodableQrWithQuietZone() {
        val live = view()
        val matrix = tvJoinQrMatrix(live.qrPayload)
        assertNotNull(matrix)
        matrix!!
        assertEquals(640, matrix.width)
        assertEquals(640, matrix.height)
        assertFalse(matrix[0, 0]) // white quiet-zone corner
        assertTrue((0 until matrix.height).any { y ->
            (0 until matrix.width).any { x -> matrix[x, y] }
        })
        val pixels = IntArray(matrix.width * matrix.height) { index ->
            if (matrix[index % matrix.width, index / matrix.width]) 0xFF000000.toInt()
            else 0xFFFFFFFF.toInt()
        }
        val source = RGBLuminanceSource(matrix.width, matrix.height, pixels)
        val decoded = QRCodeReader().decode(BinaryBitmap(HybridBinarizer(source)))
        assertEquals(live.qrPayload, decoded.text)
    }

    @Test fun phoneAndFooterProjectionUsesCurrentSessionState() {
        val empty = view()
        assertEquals(0, empty.connectedCount)
        assertEquals("NO MEDIA · IDLE", empty.playbackLabel)
        assertEquals(0, empty.upNextCount)

        val playing = view(ids = listOf("phone-b", "phone-a", "phone-a"),
            source = "youtube", state = "playing", upcoming = 2)
        assertEquals(2, playing.connectedCount)
        assertEquals("YOUTUBE · PLAYING", playing.playbackLabel)
        assertEquals(2, playing.upNextCount)
    }

    @Test fun joinProjectionExposesOnlyAggregatePhoneCount() {
        assertEquals(0, view(ids = emptyList()).connectedCount)
        assertEquals(1, view(ids = listOf("private-phone-a")).connectedCount)
        val two = view(ids = listOf("private-phone-a", "private-phone-b", "private-phone-a"))
        assertEquals(2, two.connectedCount)
        assertFalse(two.toString().contains("private-phone-a"))
        assertFalse(two.toString().contains("private-phone-b"))
    }

    @Test fun managePhonesProjectionKeepsOfflinePairsAndIndependentCounts() {
        val ui = tvManagePhonesPresentation(
            listOf("phone-a", "phone-b", "phone-a"), listOf("phone-b", "phone-b"))
        assertEquals(1, ui.connectedCount)
        assertEquals(2, ui.pairedCount)
        assertEquals(listOf("Phone 1", "Phone 2"), ui.devices.map { it.name })
        assertEquals(listOf(false, true), ui.devices.map { it.connected })
        assertEquals(listOf("phone-a", "phone-b"), ui.devices.map { it.id })
    }
}

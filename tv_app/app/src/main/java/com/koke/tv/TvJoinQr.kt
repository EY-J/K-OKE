package com.koke.tv

import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.common.BitMatrix
import com.google.zxing.qrcode.QRCodeWriter

/** The QR bitmap is created only from the live invitation supplied by the V2 server. */
internal fun tvJoinQrMatrix(invitation: String): BitMatrix? =
    invitation.takeIf { it.isNotBlank() }?.let {
        QRCodeWriter().encode(it, BarcodeFormat.QR_CODE, 640, 640,
            mapOf(EncodeHintType.MARGIN to 4))
    }

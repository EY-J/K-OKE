import com.google.zxing.BarcodeFormat;
import com.google.zxing.EncodeHintType;
import com.google.zxing.MultiFormatWriter;
import com.google.zxing.common.BitMatrix;
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel;
import java.awt.image.BufferedImage;
import java.io.File;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.Map;
import javax.imageio.ImageIO;

/** Writes a temporary QR image. The invitation arrives on stdin, not the command line. */
public class EncodeQr {
    public static void main(String[] args) throws Exception {
        if (args.length != 1) throw new IllegalArgumentException("Expected output path only");
        String encoded = new String(System.in.readAllBytes(), StandardCharsets.US_ASCII).trim();
        String payload = new String(Base64.getUrlDecoder().decode(encoded), StandardCharsets.UTF_8);
        BitMatrix bits = new MultiFormatWriter().encode(payload, BarcodeFormat.QR_CODE,
                1400, 1400, Map.of(EncodeHintType.CHARACTER_SET, "UTF-8",
                        EncodeHintType.ERROR_CORRECTION, ErrorCorrectionLevel.M,
                        EncodeHintType.MARGIN, 2));
        BufferedImage image = new BufferedImage(bits.getWidth(), bits.getHeight(),
                BufferedImage.TYPE_INT_RGB);
        for (int y = 0; y < bits.getHeight(); y++)
            for (int x = 0; x < bits.getWidth(); x++)
                image.setRGB(x, y, bits.get(x, y) ? 0x000000 : 0xFFFFFF);
        if (!ImageIO.write(image, "PNG", new File(args[0])))
            throw new IllegalStateException("PNG writer unavailable");
    }
}

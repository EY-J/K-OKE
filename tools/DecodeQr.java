import com.google.zxing.BinaryBitmap;
import com.google.zxing.DecodeHintType;
import com.google.zxing.MultiFormatReader;
import com.google.zxing.NotFoundException;
import com.google.zxing.RGBLuminanceSource;
import com.google.zxing.common.HybridBinarizer;
import java.awt.image.BufferedImage;
import java.io.File;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.Map;
import javax.imageio.ImageIO;

/** Emulator test helper: emits the ephemeral QR payload as URL-safe base64 for ADB text input. */
public class DecodeQr {
    public static void main(String[] args) throws Exception {
        BufferedImage source = ImageIO.read(new File(args[0]));
        String payload = null;
        if (args.length == 5) {
            // UI hierarchy bounds identify the live QR image without a slow
            // full-screen search. Keep the payload on stdout for the caller only.
            payload = decode(source.getSubimage(
                    Integer.parseInt(args[1]), Integer.parseInt(args[2]),
                    Integer.parseInt(args[3]), Integer.parseInt(args[4])));
        }
        if (payload == null && source.getWidth() * 9 == source.getHeight() * 16) {
            // Enlarged right-side invitation tile in the TV's 16:9 view.
            try {
                String candidate = decode(source.getSubimage(
                        source.getWidth() * 59 / 100, source.getHeight() * 46 / 100,
                        source.getWidth() * 25 / 100, source.getHeight() * 43 / 100));
                if (candidate.contains("session.invitation")) payload = candidate;
            } catch (NotFoundException ignored) { }
        }
        // Layout and emulator resolution vary. Search bounded overlapping crops
        // and return only the V2 QR; a V1 QR can also be on the same TV screen.
        for (int sizePercent : new int[] {100, 70, 50, 35, 25}) {
            if (payload != null) break;
            int width = source.getWidth() * sizePercent / 100;
            int height = source.getHeight() * sizePercent / 100;
            int stepX = Math.max(1, width / 2);
            int stepY = Math.max(1, height / 2);
            for (int y = 0; y <= source.getHeight() - height && payload == null; y += stepY) {
                for (int x = 0; x <= source.getWidth() - width; x += stepX) {
                    try {
                        String candidate = decode(source.getSubimage(x, y, width, height));
                        if (candidate.contains("session.invitation")) {
                            payload = candidate;
                            break;
                        }
                    } catch (NotFoundException ignored) { }
                }
            }
            if (payload != null) break;
        }
        if (payload == null) throw NotFoundException.getNotFoundInstance();
        System.out.println(Base64.getUrlEncoder().withoutPadding()
                .encodeToString(payload.getBytes(StandardCharsets.UTF_8)));
    }

    private static String decode(BufferedImage qr) throws Exception {
        int[] pixels = qr.getRGB(0, 0, qr.getWidth(), qr.getHeight(), null, 0, qr.getWidth());
        var bitmap = new BinaryBitmap(new HybridBinarizer(
                new RGBLuminanceSource(qr.getWidth(), qr.getHeight(), pixels)));
        return new MultiFormatReader().decode(bitmap,
                Map.of(DecodeHintType.TRY_HARDER, Boolean.TRUE)).getText();
    }
}

import java.io.InputStream;
import java.net.URI;
import java.nio.file.*;
import java.security.MessageDigest;
import java.util.HexFormat;

/** Fetches the checksum-pinned official wrapper on the first build. */
class Bootstrap {
    public static void main(String[] args) throws Exception {
        Path jar = Path.of(args[0]);
        String sha = "b3a875ddc1f044746e1b1a55f645584505f4a10438c1afea9f15e92a7c42ec13";
        if (Files.exists(jar) && sha.equals(digest(jar))) return;
        Path temp = Files.createTempFile(jar.getParent(), "wrapper-", ".jar");
        try {
            var url = URI.create("https://raw.githubusercontent.com/gradle/gradle/v9.3.1/gradle/wrapper/gradle-wrapper.jar").toURL();
            var connection = url.openConnection();
            connection.setConnectTimeout(30000);
            connection.setReadTimeout(30000);
            try (InputStream source = connection.getInputStream()) {
                Files.copy(source, temp, StandardCopyOption.REPLACE_EXISTING);
            }
            if (!sha.equals(digest(temp))) throw new SecurityException("Gradle wrapper checksum mismatch");
            Files.move(temp, jar, StandardCopyOption.REPLACE_EXISTING);
        } finally {
            Files.deleteIfExists(temp);
        }
    }
    private static String digest(Path file) throws Exception {
        return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(Files.readAllBytes(file)));
    }
}

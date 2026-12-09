import java.nio.charset.StandardCharsets
import java.nio.file.FileAlreadyExistsException
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.Paths
import java.security.MessageDigest

class Protocol {
    static final int MAX_SIZE = 10 * 1024 * 1024
    static final int BUFFER_SIZE = 64 * 1024

    static String readHeader(InputStream input) {
        def line = new StringBuilder()
        int next
        while ((next = input.read()) != -1) {
            if (next == 10) return line.toString()
            if (next > 127 || line.length() >= 256) return null
            line.append((char) next)
        }
        return null
    }

    static void sendLine(OutputStream output, String line) {
        output.write((line + '\n').getBytes(StandardCharsets.US_ASCII))
        output.flush()
    }

    static String store(InputStream input, Path destination) {
        String header = readHeader(input)
        if (header == null) return 'ERR header'
        def fields = header =~ /\APUT ([0-9]+) ([0-9a-fA-F]{64})\z/
        if (!fields.matches()) return 'ERR header'
        BigInteger size = new BigInteger(fields.group(1))
        if (size > MAX_SIZE) return 'ERR size'
        String expected = fields.group(2)
        Path temporary = Files.createTempFile(destination.parent, '.transfer-', '.part')
        try {
            def digest = MessageDigest.getInstance('SHA-256')
            byte[] buffer = new byte[BUFFER_SIZE]
            boolean complete = Files.newOutputStream(temporary).withCloseable { file ->
                int remaining = size.intValue()
                while (remaining > 0) {
                    int count = input.read(buffer, 0, Math.min(remaining, buffer.length))
                    if (count < 0) return false
                    file.write(buffer, 0, count)
                    digest.update(buffer, 0, count)
                    remaining -= count
                }
                return true
            }
            if (!complete) return 'ERR size'
            if (!expected.equalsIgnoreCase(digest.digest().encodeHex().toString())) return 'ERR checksum'
            Files.move(temporary, destination)
            return 'OK'
        } catch (FileAlreadyExistsException ignored) {
            return 'ERR exists'
        } finally {
            Files.deleteIfExists(temporary)
        }
    }

    static void server(int port, Path destination) {
        new ServerSocket(port).withCloseable { listener ->
            while (true) {
                listener.accept().withCloseable { socket ->
                    try {
                        def response = store(new BufferedInputStream(socket.inputStream), destination)
                        sendLine(socket.outputStream, response)
                    } catch (IOException ignored) {
                        try {
                            sendLine(socket.outputStream, 'ERR io')
                        } catch (IOException disconnected) {
                            // The connection has already closed.
                        }
                    }
                }
            }
        }
    }

    static void client(String host, int port, Path source) {
        def digest = MessageDigest.getInstance('SHA-256')
        byte[] buffer = new byte[BUFFER_SIZE]
        long size = Files.newInputStream(source).withCloseable { file ->
            long total = 0
            int count
            while ((count = file.read(buffer)) != -1) {
                total += count
                if (total > MAX_SIZE) throw new IOException('File exceeds 10 MiB')
                digest.update(buffer, 0, count)
            }
            return total
        }

        new Socket(host, port).withCloseable { socket ->
            def output = new BufferedOutputStream(socket.outputStream)
            sendLine(output, "PUT ${size} ${digest.digest().encodeHex()}")
            Files.newInputStream(source).withCloseable { file ->
                long remaining = size
                while (remaining > 0) {
                    int count = file.read(buffer, 0, (int) Math.min(remaining, buffer.length))
                    if (count < 0) break
                    output.write(buffer, 0, count)
                    remaining -= count
                }
            }
            output.flush()
            socket.shutdownOutput()
            def input = new BufferedReader(new InputStreamReader(socket.inputStream, StandardCharsets.US_ASCII))
            String reply = input.readLine()
            if (reply == null) throw new EOFException('Server closed the connection')
            println reply
        }
    }
}

if (args.length == 3 && args[0] == 'server') {
    Protocol.server(args[1].toInteger(), Paths.get(args[2]).toAbsolutePath())
} else if (args.length == 4 && args[0] == 'client') {
    Protocol.client(args[1], args[2].toInteger(), Paths.get(args[3]))
} else {
    System.err.println('Usage: groovy Transfer.groovy server PORT OUTPUT | client HOST PORT INPUT')
    System.exit(1)
}

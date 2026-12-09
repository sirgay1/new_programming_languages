// Build: kotlinc Main.kt -include-runtime -d mixer.jar
import java.io.File
import java.util.ArrayDeque
import java.util.concurrent.Executors
import java.util.concurrent.Future

private fun readTrack(path: String): IntArray {
    val samples = IntArray(1_000_000)
    var length = 0
    File(path).useLines { lines ->
        for (line in lines) {
            require(length < samples.size) { "$path: too many samples" }
            val sample = line.trim().toIntOrNull()
            require(sample != null && sample in -32768..32767) {
                "$path: invalid sample on line ${length + 1}"
            }
            samples[length++] = sample
        }
    }
    require(length > 0) { "$path: empty track" }
    return samples.copyOf(length)
}

fun main(args: Array<String>) {
    require(args.size in 5..19) {
        "Usage: java -jar mixer.jar BLOCK_SIZE WORKERS OUTPUT INPUT INPUT [INPUT ...]"
    }
    val requestedBlockSize = args[0].toBigInteger()
    val requestedWorkers = args[1].toBigInteger()
    require(requestedBlockSize.signum() > 0 && requestedWorkers.signum() > 0)

    val tracks = args.drop(3).map(::readTrack)
    val length = tracks.fold(0) { longest, track -> maxOf(longest, track.size) }
    val blockSize = requestedBlockSize.min(length.toBigInteger()).toInt()
    val blockCount = (length + blockSize - 1) / blockSize
    val workers = requestedWorkers.min(blockCount.toBigInteger()).toInt()
    val pool = Executors.newFixedThreadPool(workers)
    val pending = ArrayDeque<Future<IntArray>>()
    try {
        File(args[2]).bufferedWriter().use { output ->
            for (block in 0 until blockCount) {
                pending.addLast(pool.submit<IntArray> {
                    val start = block * blockSize
                    IntArray(minOf(blockSize, length - start)) { offset ->
                        val position = start + offset
                        var sum = 0
                        for (track in tracks) {
                            if (position < track.size) sum += track[position]
                        }
                        sum.coerceIn(-32768, 32767)
                    }
                })
                // Keep a bounded window of blocks in flight and write them in order.
                if (pending.size >= workers * 2 || block == blockCount - 1) {
                    do {
                        for (sample in pending.removeFirst().get()) {
                            output.write(sample.toString())
                            output.newLine()
                        }
                    } while (block == blockCount - 1 && pending.isNotEmpty())
                }
            }
        }
    } finally {
        pool.shutdownNow()
    }
}

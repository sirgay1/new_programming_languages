import core.thread : Thread;
import std.algorithm : min;
import std.bigint : BigInt;
import std.conv : to;
import std.stdio : stdin, writeln;
import std.string : split;

struct Result {
    int number;
    int divisors;

    bool betterThan(Result other) const {
        return divisors > other.divisors ||
            (divisors == other.divisors && number < other.number);
    }
}

class Blocks {
    private int next;
    private int last;
    private int blockSize;

    this(int first, int last, int blockSize) shared {
        next = first;
        this.last = last;
        this.blockSize = blockSize;
    }

    synchronized bool take(out int first, out int end) {
        if (next > last) return false;
        first = next;
        end = min(last, first + blockSize - 1);
        next = end + 1;
        return true;
    }
}

int divisorCount(int number) {
    int count = 0;
    for (int divisor = 1; divisor * divisor <= number; ++divisor) {
        if (number % divisor == 0) {
            count += divisor * divisor == number ? 1 : 2;
        }
    }
    return count;
}

Thread makeWorker(shared Blocks blocks, Result* result) {
    return new Thread({
        int first, last;
        Result best;
        while (blocks.take(first, last)) {
            for (int number = first; number <= last; ++number) {
                auto candidate = Result(number, divisorCount(number));
                if (candidate.betterThan(best)) best = candidate;
            }
        }
        *result = best;
    });
}

void main() {
    string[] tokens;
    foreach (line; stdin.byLine()) {
        tokens ~= line.split().to!(string[]);
        if (tokens.length >= 4) break;
    }
    if (tokens.length != 4) throw new Exception("Expected L R k b");
    auto first = tokens[0].to!int;
    auto last = tokens[1].to!int;
    auto workerCount = tokens[2].to!int;
    auto requestedSize = BigInt(tokens[3]);
    if (first < 1 || last < first || last > 10_000_000 || last - first > 100_000 ||
        workerCount < 1 || workerCount > 32 || requestedSize < 1) {
        throw new Exception("Parameters out of range");
    }
    auto length = last - first + 1;
    auto blockSize = requestedSize > length ? length : requestedSize.toInt();
    auto blocks = new shared Blocks(first, last, blockSize);
    auto results = new Result[workerCount];
    auto workers = new Thread[workerCount];
    foreach (index, ref worker; workers) {
        worker = makeWorker(blocks, &results[index]);
        worker.start();
    }

    Result best;
    foreach (index, worker; workers) {
        worker.join();
        if (results[index].betterThan(best)) best = results[index];
    }
    writeln(best.number, " ", best.divisors);
}

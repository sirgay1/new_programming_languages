import scala.collection.mutable
import scala.io.Source

object Main {
  def main(args: Array[String]): Unit = {
    val tokens = Source.stdin.getLines().flatMap(_.split("\\s+").iterator.filter(_.nonEmpty))
    val jobCount = tokens.next().toInt
    val edgeCount = tokens.next().toInt
    val duration = Array.fill(jobCount)(BigInt(tokens.next()))
    val successors = Array.fill(jobCount)(mutable.ArrayBuffer.empty[Int])
    val incoming = Array.fill(jobCount)(0)

    for (_ <- 0 until edgeCount) {
      val predecessor = tokens.next().toInt - 1
      val successor = tokens.next().toInt - 1
      successors(predecessor) += successor
      incoming(successor) += 1
    }

    val ready = mutable.Queue.empty[Int]
    for (job <- 0 until jobCount if incoming(job) == 0) ready.enqueue(job)
    val start = Array.fill(jobCount)(BigInt(0))
    val finish = Array.fill(jobCount)(BigInt(0))
    var processed = 0

    while (ready.nonEmpty) {
      val job = ready.dequeue()
      finish(job) = start(job) + duration(job)
      processed += 1
      for (successor <- successors(job)) {
        start(successor) = start(successor).max(finish(job))
        incoming(successor) -= 1
        if (incoming(successor) == 0) ready.enqueue(successor)
      }
    }

    if (processed != jobCount) {
      println("ERROR: cycle")
    } else {
      for (job <- 0 until jobCount) {
        println(s"${job + 1} ${start(job)} ${finish(job)}")
      }
      println(finish.foldLeft(BigInt(0))((latest, time) => latest.max(time)))
    }
  }
}

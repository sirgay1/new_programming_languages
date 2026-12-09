import std/[os, strutils]

const BlockSize = 64 * 1024

proc parseBytes(line: string): string =
  for token in line.splitWhitespace():
    if token.len != 2 or token[0] notin HexDigits or token[1] notin HexDigits:
      raise newException(ValueError, "Expected two hexadecimal digits per byte")
    result.add(char(parseHexInt(token)))

proc writePart(output: File, data: string, start, stop: int) =
  let length = stop - start
  if length > 0 and output.writeBuffer(unsafeAddr data[start], length) != length:
    raise newException(IOError, "Could not write result")

proc replaceBytes(input, output: File, needle, replacement: string): tuple[count, size: int64] =
  var chunk = newString(BlockSize)
  var carry = ""
  while true:
    let length = input.readBuffer(addr chunk[0], chunk.len)
    if length == 0:
      output.write(carry)
      result.size += carry.len
      break

    let data = carry & chunk[0 ..< length]
    var cursor = 0
    while true:
      let found = data.find(needle, cursor)
      if found < 0:
        # The final needle.len - 1 bytes may start a match in the next block.
        let safeEnd = max(cursor, data.len - needle.len + 1)
        output.writePart(data, cursor, safeEnd)
        result.size += safeEnd - cursor
        carry = data[safeEnd ..< data.len]
        break

      output.writePart(data, cursor, found)
      output.write(replacement)
      result.size += found - cursor + replacement.len
      inc result.count
      cursor = found + needle.len

proc main() =
  let inputPath = stdin.readLine()
  let outputPath = stdin.readLine()
  let needle = parseBytes(stdin.readLine())
  let replacement = parseBytes(stdin.readLine())
  if needle.len notin 1 .. 64:
    raise newException(ValueError, "The search sequence must contain 1 to 64 bytes")
  if fileExists(outputPath) and sameFile(inputPath, outputPath):
    raise newException(ValueError, "The output file must be separate from the input")

  let input = open(inputPath, fmRead)
  defer: input.close()
  let output = open(outputPath, fmWrite)
  defer: output.close()
  let result = replaceBytes(input, output, needle, replacement)
  output.flushFile()
  echo "REPLACEMENTS ", result.count
  echo "BYTES ", result.size

try:
  main()
except CatchableError as err:
  stderr.writeLine(err.msg)
  quit(1)

require 'pathname'
require 'tempfile'

def copy_fragment(output, path, first, last)
  written = 0
  File.open(path, 'rb:UTF-8') do |source|
    source.each_line.with_index(1) do |line, number|
      next if number < first

      raise ArgumentError, 'invalid UTF-8 in source' unless line.valid_encoding?

      output.write(line.sub(/\r?\n\z/, ''), "\n")
      written += 1
      break if number == last
    end
  end
  raise ArgumentError, 'range extends past the end of the source file' if written != last - first + 1

  written
end

def assemble(list_path, output_path)
  list_dir = File.dirname(File.expand_path(list_path))
  output_dir = File.dirname(File.expand_path(output_path))
  fragments = 0
  lines = 0

  Tempfile.create('.assembly-', output_dir) do |output|
    output.binmode
    File.open(list_path, 'rb:UTF-8') do |list|
      list.each_line.with_index(1) do |line, number|
        begin
          raise ArgumentError, 'invalid UTF-8' unless line.valid_encoding?

          fields = line.sub(/\r?\n\z/, '').split("\t", -1)
          path, start_text, end_text = fields
          unless fields.size == 3 && !path.empty? && Pathname.new(path).relative? &&
                 /\A[0-9]+\z/.match?(start_text) && /\A[0-9]+\z/.match?(end_text)
            raise ArgumentError, 'expected a relative path and two line numbers'
          end

          first = start_text.to_i
          last = end_text.to_i
          raise ArgumentError, 'invalid line range' unless first.positive? && first <= last

          lines += copy_fragment(output, File.join(list_dir, path), first, last)
          fragments += 1
        rescue ArgumentError, SystemCallError, IOError => error
          raise "Edit list line #{number}: #{error.message}"
        end
      end
    end
    output.close
    File.rename(output.path, output_path)
  end

  puts "FRAGMENTS #{fragments}", "LINES #{lines}"
end

begin
  list_path, output_path = 2.times.map { $stdin.gets&.chomp }
  raise ArgumentError, 'expected edit list and output paths on stdin' if [list_path, output_path].any? { |p| p.nil? || p.empty? }

  assemble(list_path, output_path)
rescue StandardError => error
  warn error.message
  exit 1
end

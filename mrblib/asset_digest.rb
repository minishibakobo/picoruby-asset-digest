class AssetDigest
  CACHE_CONTROL = "Cache-Control: public, max-age=31536000, immutable".freeze
  CHUNK = 65_536

  attr_reader :paths

  def self.publish(root, prefix: "/v/")
    digest = new(root, prefix: prefix)
    yield digest
    digest
  end

  def self.resolve(paths, path)
    return path unless paths
    return paths[path] if paths[path]

    paths.each do |from, to|
      return "#{to}#{path[from.length..]}" if from.end_with?("/") && path.start_with?(from)
    end
    path
  end

  def self.fingerprint(text)
    digest = MbedTLS::Digest.new(:sha256)
    digest.update(text)
    digest.finish.unpack1("H*")[0, 16]
  end

  def self.file_sha256(path)
    digest = MbedTLS::Digest.new(:sha256)
    File.open(path, "rb") do |file|
      while (chunk = file.read(CHUNK)) && !chunk.empty?
        digest.update(chunk)
      end
    end
    digest.finish.unpack1("H*")
  end

  def initialize(root, prefix: "/v/")
    @root = root
    @prefix = prefix
    @paths = {}
  end

  def bundle(*entries)
    files = []
    entries.each { |entry| files += files_of(entry) }
    return if files.empty?

    id = AssetDigest.fingerprint(files.map { |f| "#{f}\t#{AssetDigest.file_sha256(File.join(@root, f))}\n" }.sort.join)
    files.each { |file| copy(File.join(@root, file), File.join(@root, @prefix[1..], id, file)) }
    entries.each { |entry| @paths[entry] = "#{@prefix}#{id}#{entry}" }
  end

  def headers
    "#{@prefix}*\n  #{CACHE_CONTROL}\n"
  end

  private

  def files_of(entry)
    relative = entry[1..]
    full = File.join(@root, relative)
    if entry.end_with?("/")
      File.directory?(full) ? walk(full, relative.chomp("/")) : []
    else
      File.file?(full) ? [relative] : []
    end
  end

  def walk(dir, relative)
    found = []
    Dir.entries(dir).sort.each do |name|
      next if name == "." || name == ".."

      path = File.join(dir, name)
      if File.directory?(path)
        found += walk(path, "#{relative}/#{name}")
      elsif File.file?(path)
        found << "#{relative}/#{name}"
      end
    end
    found
  end

  def copy(from, to)
    mkdir_p(File.dirname(to))
    File.open(from, "rb") do |input|
      File.open(to, "wb") do |output|
        while (chunk = input.read(CHUNK)) && !chunk.empty?
          output.write(chunk)
        end
      end
    end
  end

  def mkdir_p(dir)
    return if File.directory?(dir)

    mkdir_p(File.dirname(dir))
    Dir.mkdir(dir)
  end
end

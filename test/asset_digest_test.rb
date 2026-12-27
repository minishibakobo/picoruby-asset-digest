require "asset_digest"

class AssetDigestTest < Picotest::Test
  def setup
    io = IO.popen("mktemp -d")
    @root = io.read.split("\n").first
    io.close
    write("style.css", "body { margin: 0; }")
    write("app.js", "run();")
    write("dist/boot.js", "import('./main.js');")
    write("dist/nested/main.js", "main();")
  end

  def teardown
    io = IO.popen("rm -rf #{@root}")
    io.read
    io.close
  end

  def write(relative_path, content)
    path = File.join(@root, relative_path)
    make_dir(File.dirname(path))
    File.open(path, "w") { |f| f.write(content) }
  end

  def make_dir(dir)
    return if File.directory?(dir)

    make_dir(File.dirname(dir))
    Dir.mkdir(dir)
  end

  def read(relative_path)
    File.open(File.join(@root, relative_path), "r") { |f| f.read }
  end

  def publish
    AssetDigest.publish(@root) do |assets|
      assets.bundle("/style.css", "/app.js")
      assets.bundle("/dist/")
    end
  end

  def test_files_of_a_bundle_share_one_fingerprint_and_are_copied_under_it
    paths = publish.paths
    style = paths["/style.css"]
    id = style[3, style.length - 3 - "/style.css".length]
    assert_equal(16, id.length)
    assert_equal("/v/#{id}/app.js", paths["/app.js"])
    assert_equal("body { margin: 0; }", read("v/#{id}/style.css"))
  end

  def test_a_directory_moves_as_a_whole_so_its_files_still_find_each_other
    dist = publish.paths["/dist/"][1..]
    assert_equal("import('./main.js');", read("#{dist}boot.js"))
    assert_equal("main();", read("#{dist}nested/main.js"))
  end

  def test_the_fingerprint_changes_only_when_the_content_does
    first = publish
    assert_equal(first.paths, publish.paths)
    write("dist/nested/main.js", "main(1);")
    second = publish
    assert_equal(first.paths["/style.css"], second.paths["/style.css"])
    assert_not_equal(first.paths["/dist/"], second.paths["/dist/"])
  end

  def test_a_missing_file_makes_no_entry
    digest = AssetDigest.publish(@root) { |assets| assets.bundle("/missing.css", "/missing/") }
    assert_equal({}, digest.paths)
  end

  def test_a_prefix_moves_the_copies_and_the_headers
    digest = AssetDigest.publish(@root, prefix: "/assets/") { |assets| assets.bundle("/style.css") }
    assert_true(digest.paths["/style.css"].start_with?("/assets/"))
    assert_equal("body { margin: 0; }", read(digest.paths["/style.css"][1..]))
    assert_equal("/assets/*\n  Cache-Control: public, max-age=31536000, immutable\n", digest.headers)
  end

  def test_the_headers_cache_only_the_fingerprinted_paths_for_good
    assert_equal("/v/*\n  Cache-Control: public, max-age=31536000, immutable\n", publish.headers)
  end

  def test_the_file_digest_is_the_sha256_of_the_file
    assert_equal("e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855", digest_of(""))
    assert_equal("2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824", digest_of("hello"))
  end

  def digest_of(content)
    write("probe.txt", content)
    AssetDigest.file_sha256(File.join(@root, "probe.txt"))
  end

  def test_resolve_maps_a_file_and_a_path_inside_a_directory
    paths = { "/style.css" => "/v/a/style.css", "/dist/" => "/v/b/dist/" }
    assert_equal("/v/a/style.css", AssetDigest.resolve(paths, "/style.css"))
    assert_equal("/v/b/dist/boot.js", AssetDigest.resolve(paths, "/dist/boot.js"))
    assert_equal("/other.js", AssetDigest.resolve(paths, "/other.js"))
    assert_equal("/style.css.map", AssetDigest.resolve(paths, "/style.css.map"))
    assert_equal("/style.css", AssetDigest.resolve(nil, "/style.css"))
  end
end

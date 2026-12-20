# picoruby-asset-digest

A PicoRuby mrbgem that copies web assets under a content fingerprint and maps each original path to
its fingerprinted path. The copies are served with a `Cache-Control: immutable` rule.

- A bundle is one or more files or directories. Files of one bundle share one fingerprint.
- The fingerprint is the first 16 hex digits of a SHA-256 over the path and the SHA-256 of each file
  in the bundle. It changes only when a path or the content of a file in the bundle does.
- A directory is copied with its tree, so relative paths between its files stay valid.
- `AssetDigest.publish` runs on the PicoRuby host VM (`PICORB_PLATFORM_POSIX`) and uses `File`, `Dir`
  and `MbedTLS::Digest` (picoruby-mbedtls). `AssetDigest.resolve` uses none of them and runs on any
  PicoRuby VM.

## Installation

Add the gem to your build config, pinned to a commit SHA of this repository. The gem declares no
dependency: add picoruby-mbedtls to a build that calls `AssetDigest.publish`.

```ruby
conf.gem core: 'picoruby-mbedtls' # for AssetDigest.publish
conf.gem github: 'minishibakobo/picoruby-asset-digest', checksum_hash: '<commit SHA>'
```

## Usage

`AssetDigest.publish(root, prefix: "/v/")` yields an `AssetDigest`, and returns it after the block.
`bundle` takes paths under `root`, each starting with `/`. A path ending in `/` is a directory. A path
that does not exist adds nothing. Each bundle is copied to `<root><prefix><fingerprint>/`, keeping its
paths.

```ruby
digest = AssetDigest.publish("public") do |assets|
  assets.bundle("/style.css", "/app.js") # files that share one fingerprint
  assets.bundle("/wasm/")                # a directory
end
```

`paths` is a Hash from each path given to `bundle` to its fingerprinted path. `headers` is a rule in
the `_headers` format of Cloudflare Workers static assets and Cloudflare Pages. The gem writes no file
other than the copies; write `paths` and `headers` where your site reads them.

```ruby
digest.paths
# => {"/style.css" => "/v/1f0c2d4e6a8b9c0d/style.css", "/app.js" => "/v/1f0c2d4e6a8b9c0d/app.js",
#     "/wasm/" => "/v/9ab2c3d4e5f60718/wasm/"}

digest.headers
# => "/v/*\n  Cache-Control: public, max-age=31536000, immutable\n"

File.open("public/_headers", "w") { |f| f.write(digest.headers) }
```

`AssetDigest.resolve(paths, path)` returns the fingerprinted path of a file, also of a file inside a
bundled directory. It returns `path` unchanged when `paths` is `nil` or has no entry for it.

```ruby
AssetDigest.resolve(digest.paths, "/style.css")    # => "/v/1f0c2d4e6a8b9c0d/style.css"
AssetDigest.resolve(digest.paths, "/wasm/app.js")  # => "/v/9ab2c3d4e5f60718/wasm/app.js"
AssetDigest.resolve(digest.paths, "/other.js")     # => "/other.js"
AssetDigest.resolve(nil, "/style.css")             # => "/style.css"
```

## Test

Requires Ruby with Bundler, git, a C compiler and the OpenSSL libraries.

```console
bundle install
bundle exec rake test
```

The Rakefile fetches PicoRuby at the commit in `PICORUBY_COMMIT` into `vendor/picoruby`, builds a host
VM with this gem and runs `test/` on it. `PICORUBY_SOURCE=<checkout>` copies a complete PicoRuby
checkout at that commit instead of cloning.

## License

MIT

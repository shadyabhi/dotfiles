require "json"
require "open3"
require "tmpdir"

def rex(*args)
  stdout, stderr, status = Open3.capture3("rex", *args)
  raise "rex #{args.first}: #{stderr}" unless status.success?
  stdout.empty? ? nil : JSON.parse(stdout)
end

def blocks(session)
  rex("block", "ls", "-s", session, "--json").fetch("blocks")
end

def reviews(session, window)
  blocks(session).select { |b| b["window_id"] == window && b["label"] == "revdiff" }
end

def press(session, block)
  keymap = rex("do", "-e", 'return rex.call("client.keymap", {})', "--json")
  binding = keymap.fetch("bindings").find { |b| b["keys"] == ["ctrl+cmd+d"] }
  raise "Shortcut is not bound to revdiff" unless binding && binding["action"] == "rexdiff_show"
  rex("do", "-s", session, "-b", block, "--origin", "key", binding.fetch("action"), "--json")
end

def check(rows, name)
  yield
  rows << "| #{name} | PASS |"
end

def assert(value, message)
  raise message unless value
end

rows = []
session = nil
report = "/tmp/rex-revdiff-toggle-verification.md"
begin
  Dir.mktmpdir("rex-revdiff-toggle-") do |directory|
    created = rex("new", "revdiff-toggle-verification", "-c", directory, "--shell", "none", "--json", "--", "/bin/sh")
    session = created.fetch("session_id")
    window = created.fetch("initial_windows").first.fetch("window_id")
    source = created.fetch("initial_windows").first.fetch("block_ids").first

    check(rows, "Outside Git, repeated presses report a warning without changing layout or focus") do
      before = rex("api", "call", "-s", session, "session.view", "{}")
      2.times do
        warning = nil
        begin
          press(session, source)
        rescue StandardError => error
          warning = error.message
        end
        assert(warning && warning.include?("No Git working tree found"), "Expected a no-repository warning, got #{warning.inspect}")
        File.write("/tmp/rex-revdiff-no-repo-warning.txt", warning)
        after = rex("api", "call", "-s", session, "session.view", "{}")
        File.write("/tmp/rex-revdiff-no-repo-layout.json", JSON.pretty_generate({ before: before, after: after }))
        assert(after == before, "No-repository shortcut changed the layout or focus")
      end
    end

    assert(system("git", "init", "-q", directory), "Could not create fixture repository")
    File.write(File.join(directory, "toggle-fixture.txt"), "revdiff toggle verification\n")

    check(rows, "First press opens one real revdiff pane and preserves source focus") do
      press(session, source)
      assert(reviews(session, window).length == 1, "Expected one review pane")
      focused = rex("session", "inspect", session, "--json").fetch("windows").find { |w| w["window_id"] == window }.fetch("focused_block_id")
      assert(focused == source, "Opening review moved focus")
      review = reviews(session, window).first.fetch("block_id")
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 10
      loop do
        output, status = Open3.capture2("rex", "capture", "-s", session, "-b", review, "--trim")
        if status.success? && output.include?("toggle-fixture.txt")
          File.write("/tmp/rex-revdiff-toggle-screen.txt", output)
          break
        end
        raise "Real revdiff did not render the fixture" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        sleep 0.05
      end
    end

    check(rows, "Second press closes review instead of creating another pane") do
      press(session, source)
      assert(reviews(session, window).empty?, "Second press left #{reviews(session, window).length} review panes open")
      assert(blocks(session).map { |b| b["block_id"] } == [source], "Source pane was changed")
    end

    check(rows, "Repeated presses alternate open and closed") do
      6.times do |index|
        press(session, source)
        assert(reviews(session, window).length == (index.even? ? 1 : 0), "Wrong state after repeated press #{index + 1}")
      end
    end

    check(rows, "Shortcut from focused review closes that review") do
      press(session, source)
      review = reviews(session, window).first.fetch("block_id")
      rex("focus", "-s", session, review)
      press(session, review)
      assert(reviews(session, window).empty?, "Focused review did not close")
      assert(blocks(session).any? { |b| b["block_id"] == source }, "Source pane closed")
    end

    check(rows, "Manual close allows the next press to reopen") do
      press(session, source)
      rex("block", "close", "-s", session, reviews(session, window).first.fetch("block_id"))
      press(session, source)
      assert(reviews(session, window).length == 1, "Manual close left stale toggle state")
    end

    check(rows, "Configuration reload preserves detection of an open review") do
      rex("config", "reload", "--json")
      press(session, source)
      assert(reviews(session, window).empty?, "Reload lost open review state")
    end

    check(rows, "Each tab toggles independently and preserves unrelated panes") do
      press(session, source)
      first_review = reviews(session, window).first.fetch("block_id")
      other = rex("window", "new", "-s", session, "Other", "-c", directory, "--shell", "none", "--json", "--", "/bin/sh")
      other_source = other.fetch("block_ids").first
      other_window = other.fetch("window_id")
      extra = rex("split", "-s", session, "-b", other_source, "--label", "unrelated", "--shell", "none", "--json", "--", "/bin/sh").fetch("block_ids").first
      press(session, other_source)
      assert(reviews(session, other_window).length == 1, "Other tab did not open review")
      press(session, extra)
      assert(reviews(session, other_window).empty?, "Other source in same tab did not close review")
      assert(reviews(session, window).map { |b| b["block_id"] } == [first_review], "Other tab's review changed")
      assert(blocks(session).any? { |b| b["block_id"] == extra }, "Unrelated pane closed")
      press(session, source)
      assert(reviews(session, window).empty?, "First tab did not close independently")
    end

    check(rows, "Nested folders and a working tree with a .git file open normally") do
      nested = File.join(directory, "nested folder with ' quotes")
      Dir.mkdir(nested)
      Dir.mktmpdir("rex-git-file-") do |separate|
        checkout = File.join(separate, "checkout")
        assert(system("git", "init", "-q", "--separate-git-dir", File.join(separate, "metadata"), checkout), "Could not create .git file fixture")
        [nested, checkout].each do |cwd|
          tab = rex("window", "new", "-s", session, "Git directory check", "-c", cwd, "--shell", "none", "--json", "--", "/bin/sh")
          pane = tab.fetch("block_ids").first
          press(session, pane)
          assert(reviews(session, tab.fetch("window_id")).length == 1, "Git working tree was rejected: #{cwd}")
          press(session, pane)
          rex("window", "close", "-s", session, tab.fetch("window_id"))
        end
      end
    end

    check(rows, "Bare repositories report a warning without opening a review") do
      Dir.mktmpdir("rex-bare-") do |bare|
        assert(system("git", "init", "-q", "--bare", bare), "Could not create bare repository")
        tab = rex("window", "new", "-s", session, "Bare repository", "-c", bare, "--shell", "none", "--json", "--", "/bin/sh")
        warning = nil
        begin
          press(session, tab.fetch("block_ids").first)
        rescue StandardError => error
          warning = error.message
        end
        assert(warning && warning.include?("No Git working tree found"), "Bare repository was not rejected")
        assert(reviews(session, tab.fetch("window_id")).empty?, "Bare repository opened a review")
        rex("window", "close", "-s", session, tab.fetch("window_id"))
      end
    end
  end
rescue StandardError => error
  rows << "| #{error.message.gsub("|", "/")} | FAIL |"
  raise
ensure
  rex("kill", session) if session
  content = "# Revdiff toggle verification\n\nResolves Ctrl+Cmd+D from the live keymap and invokes its action with key origin, as the Rex client does. Uses the running Rex server, disposable folders and Git repositories, and the installed revdiff.\n\n| Scenario | Result |\n| --- | --- |\n#{rows.join("\n")}\n\nRendered review capture: `/tmp/rex-revdiff-toggle-screen.txt`. No-repository warning: `/tmp/rex-revdiff-no-repo-warning.txt`. The no-repository test compares session views to confirm unchanged layout and focus.\nRepeat with `ruby mods/git/verify-revdiff-toggle.rb`. Disposable sessions are removed automatically.\n"
  File.write(report, content)
  puts content
end

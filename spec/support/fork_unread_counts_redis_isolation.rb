# FORK: start every unread-counts example with an empty Redis double.
#
# Tests use MockRedis for $alfred (config/initializers/01_redis.rb), and nothing
# empties it between examples, so keys from every earlier spec stay for the
# whole run. Conversations::UnreadCounts::Store#delete_matching deletes keys
# while it walks Redis::Alfred.scan_each(count: 1000). MockRedis's scan cursor
# is a position in the current key list, so a delete during a walk over more
# than 1000 keys moves the next keys under the cursor and the walk skips them.
# Real Redis SCAN does not miss keys that exist for the whole walk, so
# production is unaffected.
#
# The 4.20.3 sync (2026-12-06) pushed the leftover keys past 1000 in the
# fork's sync spec run. builder_spec.rb:29 then found READY::ASSIGNMENT still
# set after build_base!. It passed alone and on pre-sync develop.
#
# Scoped to the unread-counts specs: their code is the only app code that
# deletes during a scan. A suite-wide flush would also run before every
# example of specs that set up Redis-backed state in before_all.
# Fork-only file, so no upstream merge conflict.
# Error log: agentic-str docs/mesh-crm-fork/error-log/2026-12-07-mock-redis-scan-skips-keys-deleted-mid-scan.md
RSpec.configure do |config|
  config.before(file_path: %r{/spec/services/conversations/unread_counts/}) do
    $alfred.with(&:flushdb) # rubocop:disable Style/GlobalVars
  end
end

setup_file() {
  bats_require_minimum_version 1.5.0

  # Point Git to a test repo in `tmp` directory
  export GIT_DIR=tmp/.git
  export GIT_WORK_TREE=tmp
  export TEST_FILE=tmp/test
}

setup() {
  load 'test_helper/bats-support/load'
  load 'test_helper/bats-assert/load'
  mkdir -p tmp
}

teardown() {
  rm -rf tmp
  rm -f .git-semver-release.properties
}

@test "Fail if Git repository is not initialized" {
  run --separate-stderr ./git-semver-release version
  assert_failure 4
  assert_stderr 'fatal: not a Git repository'
}

@test "Fail if Git repository is empty" {
  # Initialize Git repository
  initialize

  run --separate-stderr ./git-semver-release version
  assert_failure 5
  assert_stderr 'error: no commits yet'
}

@test "Detect dirty tree with untracked files" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create an untracked file
  printf 'untracked' > tmp/untracked

  run ./git-semver-release version
  assert_success
  assert_output --regexp '\.dirty$'
}

@test "Detect dirty tree with unstaged modifications" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Modify tracked file without staging
  printf 'modified' > "$TEST_FILE"

  run ./git-semver-release version
  assert_success
  assert_output --regexp '\.dirty$'
}

@test "Detect dirty tree with staged but uncommitted changes" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Stage a change without committing
  printf 'staged' > "$TEST_FILE"
  git add test

  run ./git-semver-release version
  assert_success
  assert_output --regexp '\.dirty$'
}

@test "Fail release when tree is dirty" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Modify tracked file without staging
  printf 'modified' > "$TEST_FILE"

  run --separate-stderr ./git-semver-release patch 'Release'
  assert_failure 7
  assert_stderr 'error: uncommitted changes found'
}

@test "Calculate version for commit without previous release" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'

  run ./git-semver-release version
  assert_success
  assert_output --regexp '^0\.1\.0-main\.1\.[0-9a-f]{7}$'
}

@test "Prefix an all-digit short SHA starting with zero without previous release" {
  # Initialize Git repository
  initialize
  # Create initial commit whose short SHA would be an invalid SemVer identifier
  commit_with_sha 'fix: 1444' '0485762'

  run --separate-stderr ./git-semver-release version
  assert_success
  assert_output '0.1.0-main.1.g0485762'
}

@test "Prefix an all-digit short SHA starting with zero after a release" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit_with_sha 'Initial' '6084008'
  # Create initial release tag
  tag "v1.0.0"
  # Create another commit whose short SHA would be an invalid SemVer identifier
  commit_with_sha 'fix: 977' '0441823'

  run --separate-stderr ./git-semver-release version
  assert_success
  assert_output '1.0.1-main.1.g0441823'
}

@test "Do not prefix an all-digit short SHA starting with another digit" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit_with_sha 'Initial' '6084008'
  # Create initial release tag
  tag "v1.0.0"
  # Create another commit
  commit_with_sha 'fix: 49' '4461256'

  run --separate-stderr ./git-semver-release version
  assert_success
  assert_output '1.0.1-main.1.4461256'
}

@test "Do not prefix a short SHA starting with zero that contains a letter" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit_with_sha 'Initial' '6084008'
  # Create initial release tag
  tag "v1.0.0"
  # Create another commit
  commit_with_sha 'fix: 30' '051966b'

  run --separate-stderr ./git-semver-release version
  assert_success
  assert_output '1.0.1-main.1.051966b'
}

@test "Create initial conventional release" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'fix: initial fix'

  run ./git-semver-release conventional 'Initial'
  assert_success
  assert_output '0.1.0'

  run git tag --points-at HEAD
  assert_output --regexp '^v0\.1\.0$'
}

@test "Get version of the latest tag pointing to the same commit" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v0.0.0"
  # Create second release tag
  tag "v0.0.1"

  run ./git-semver-release version
  assert_success
  assert_output --regexp '^0\.0\.1$'
}

@test "Get version of the highest release tag when a pre-release tag shares the commit" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create annotated release tag (git describe prefers it at the same commit)
  tag "v1.0.0"
  # Create higher lightweight release tag on the same commit
  lightweight_tag "v1.1.0"
  # Create pre-release tag that sorts above both release tags
  lightweight_tag "v1.2.0-rc.1"

  run ./git-semver-release version
  assert_success
  assert_output '1.1.0'
}

@test "Create patch release from the highest release tag when a pre-release tag shares the commit" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create annotated release tag (git describe prefers it at the same commit)
  tag "v1.0.0"
  # Create higher lightweight release tag on the same commit
  lightweight_tag "v1.1.0"
  # Create pre-release tag that sorts above both release tags
  lightweight_tag "v1.2.0-rc.1"
  # Create another commit
  commit 'Second'

  run ./git-semver-release patch
  assert_success
  assert_output '1.1.1'
}

@test "Create patch release without previous release" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'

  run ./git-semver-release patch 'Release'
  assert_success
  assert_output '0.1.0'
  run git tag --points-at HEAD
  assert_output --regexp '^v0\.1\.0$'
}

@test "Create minor release without previous release" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'

  run ./git-semver-release minor 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v0\.1\.0$'
}

@test "Create major release without previous release" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'

  # Create release
  run ./git-semver-release major 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v1\.0\.0$'
}

@test "Create patch release with previous release" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v0.0.0"
  # Create second commit
  commit 'Second'

  run ./git-semver-release patch 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v0\.0\.1$'
}

@test "Create patch release when HEAD is at the latest tag" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.2.3"

  run ./git-semver-release patch 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --partial 'v1.2.4'
}

@test "Create minor release with previous release" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v0.0.0"
  # Create second commit
  commit 'Second'

  run ./git-semver-release minor 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v0\.1\.0$'
}

@test "Create major release with previous release" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v0.0.0"
  # Create second commit
  commit 'Second'

  # Create release
  run ./git-semver-release major 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v1\.0\.0$'
}

@test "Calculate version of patch release" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v0.0.0"
  # Create second commit
  commit 'Second'
  # Create second release tag
  tag "v0.0.1"

  run ./git-semver-release version
  assert_success
  assert_output --regexp '^0\.0\.1$'
}

@test "Create conventional commit release without previous tag" {
  # Initialize Git repository
  initialize
  # Create conventional commit
  commit 'feat: initial feature'

  run ./git-semver-release conventional 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v0\.1\.0$'
}

@test "Create patch release with conventional commit" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v0.0.0"
  # Create conventional commit
  commit 'fix: fix'

  run ./git-semver-release conventional 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v0\.0\.1$'
}

@test "Create minor release with conventional commit" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v0.0.0"
  # Create conventional commit
  commit 'feat: feature'

  run ./git-semver-release conventional 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v0\.1\.0$'
}

@test "Create minor release with scoped conventional commit" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v0.0.0"
  # Create scoped conventional commit
  commit 'feat(auth): add login'

  run ./git-semver-release conventional 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v0\.1\.0$'
}

@test "Create major release with conventional commit using bang" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v0.0.0"
  # Create conventional commit
  commit 'feat!: feature'

  run ./git-semver-release conventional 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v1\.0\.0$'
}

@test "Create major release with scoped conventional commit using bang" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v0.0.0"
  # Create scoped conventional commit with bang
  commit 'refactor(api)!: redesign endpoints'

  run ./git-semver-release conventional 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v1\.0\.0$'
}

@test "Create major release with conventional commit using footer" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v0.0.0"
  # Create conventional commit
  commit $'feat: feature\n\nBREAKING CHANGE: breaking change'

  run ./git-semver-release conventional 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v1\.0\.0$'
}

@test "Create major release with hyphenated BREAKING-CHANGE footer" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v0.0.0"
  # The footer alone triggers major, even with a non-releasable type
  commit $'refactor: drop legacy API\n\nBREAKING-CHANGE: legacy API removed'

  run ./git-semver-release conventional 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v1\.0\.0$'
}

@test "Scan all commits since last tag: fix then feat bumps minor" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v0.0.0"
  # Create multiple conventional commits
  commit 'fix: first fix'
  commit 'feat: new feature'
  commit 'fix: second fix'

  run ./git-semver-release conventional 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v0\.1\.0$'
}

@test "Scan all commits since last tag: feat then breaking change bumps major" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v0.0.0"
  # Create multiple conventional commits
  commit 'feat: new feature'
  commit 'feat!: breaking feature'
  commit 'fix: small fix'

  run ./git-semver-release conventional 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v1\.0\.0$'
}

@test "Expand version placeholder in tag message" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'

  run ./git-semver-release patch 'Release $version'
  assert_success
  run git tag -n1 --points-at HEAD
  assert_output --regexp 'Release 0\.1\.0'
}

@test "Detect dirty tree with commits beyond tag" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create release tag
  tag "v1.0.0"
  # Create another commit
  commit 'Second'
  # Modify tracked file without staging
  printf 'modified' > "$TEST_FILE"

  run ./git-semver-release version
  assert_success
  assert_output --regexp '\.dirty$'
}

@test "Scan all commits since last tag: earlier feat wins over latest fix" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Create multiple conventional commits — feat is earlier, fix is latest
  commit 'feat: add search'
  commit 'fix: typo'

  run ./git-semver-release conventional 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v1\.1\.0$'
}

@test "Auto-bump patch with fix commit beyond tag" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Create a fix commit
  commit 'fix: typo'

  run ./git-semver-release conventional 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v1\.0\.1$'
}

@test "Auto-bump patch with perf commit beyond tag" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Create a perf commit
  commit 'perf: optimize query'

  run ./git-semver-release conventional 'Release'
  assert_success
  run git tag --points-at HEAD
  assert_output --regexp '^v1\.0\.1$'
}

@test "Push tag and branch commits to remote with --push flag" {
  # Initialize bare remote repository
  env -u GIT_DIR -u GIT_WORK_TREE git init --bare tmp/remote
  # Initialize Git repository
  initialize
  git remote add origin "$PWD/tmp/remote"
  # Create initial commit
  commit 'fix: initial fix'

  run --separate-stderr ./git-semver-release patch --push
  assert_success
  assert_output '0.1.0'

  # Verify tag was pushed to remote
  run env -u GIT_DIR -u GIT_WORK_TREE git -C tmp/remote tag
  assert_output 'v0.1.0'

  # Verify branch commits were pushed to remote
  run env -u GIT_DIR -u GIT_WORK_TREE git -C tmp/remote rev-parse "$(git rev-parse HEAD)"
  assert_success
}

@test "Skip release when all commits are non-releasable" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Create non-releasable commits
  commit 'chore: update deps'
  commit 'docs: update readme'

  run --separate-stderr ./git-semver-release conventional
  assert_failure 9
  assert_stderr 'error: no releasable changes found'
}

@test "Skip release for non-conventional commits" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Create a non-conventional commit
  commit 'update something'

  run --separate-stderr ./git-semver-release conventional
  assert_failure 9
  assert_stderr 'error: no releasable changes found'
}

@test "No patch bump when HEAD is at the latest tag" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create release tag
  tag "v1.0.0"

  run ./git-semver-release version
  assert_success
  assert_output --regexp '^1\.0\.0$'
}

@test "release-tag prints tag when HEAD is on a release" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create release tag
  tag "v1.2.3"

  run ./git-semver-release release-tag
  assert_success
  assert_output 'v1.2.3'
}

@test "release-tag prints lightweight tag when HEAD is on a release" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create lightweight release tag
  lightweight_tag "v1.2.3"

  run ./git-semver-release release-tag
  assert_success
  assert_output 'v1.2.3'
}

@test "release-tag prints empty string when HEAD is on a release with dirty tree" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create release tag
  tag "v1.2.3"
  # Dirty the working tree
  printf 'modified' > "$TEST_FILE"

  run ./git-semver-release release-tag
  assert_success
  assert_output ''
}

@test "release-tag prints empty string when HEAD is not on a release" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create release tag
  tag "v1.2.3"
  # Move HEAD past the release
  commit 'Second'

  run ./git-semver-release release-tag
  assert_success
  assert_output ''
}

@test "release-tag ignores pre-release tags at HEAD" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create pre-release tag only (no stable release at HEAD)
  tag "v1.2.3-alpha.1"

  run ./git-semver-release release-tag
  assert_success
  assert_output ''
}

@test "Non-conventional bang message does not trigger major bump" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Create a non-conventional commit with bang
  commit 'this is not conventional!: something'

  run --separate-stderr ./git-semver-release conventional
  assert_failure 9
  assert_stderr 'error: no releasable changes found'
}

@test "Message starting with feat prefix but not a conventional commit does not trigger minor bump" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Create a commit that starts with 'feat' but is not a conventional commit
  commit 'featuring: new stuff'

  run --separate-stderr ./git-semver-release conventional
  assert_failure 9
  assert_stderr 'error: no releasable changes found'
}

@test "Dry run does not create tag for explicit release" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'

  run --separate-stderr ./git-semver-release patch --dry-run
  assert_success
  assert_stderr 'Would release 0.1.0'

  # Verify no tag was created
  run git tag
  assert_output ''
}

@test "Dry run does not create tag for conventional release" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Create conventional commit
  commit 'feat: new feature'

  run --separate-stderr ./git-semver-release conventional --dry-run
  assert_success
  assert_stderr 'Would release 1.1.0'

  # Verify no new tag was created
  run git tag
  assert_output 'v1.0.0'
}

@test "Dry run does not push tag" {
  # Initialize bare remote repository
  env -u GIT_DIR -u GIT_WORK_TREE git init --bare tmp/remote
  # Initialize Git repository
  initialize
  git remote add origin "$PWD/tmp/remote"
  # Create initial commit
  commit 'fix: initial fix'

  run --separate-stderr ./git-semver-release patch --push --dry-run
  assert_success
  assert_stderr 'Would release 0.1.0'

  # Verify no tag was pushed to remote
  run env -u GIT_DIR -u GIT_WORK_TREE git -C tmp/remote tag
  assert_output ''
}

@test "Use custom tag prefix from config" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create custom config with empty prefix
  printf 'tag_prefix=\n' > .git-semver-release.properties
  # Create release tag without prefix
  tag "1.0.0"
  # Create another commit
  commit 'fix: bug fix'

  run ./git-semver-release conventional
  assert_success
  assert_output '1.0.1'
  run git tag --points-at HEAD
  assert_output --regexp '^1\.0\.1$'
}

@test "Use custom dirty indicator from config" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create custom config
  printf 'dirty_indicator=modified\n' > .git-semver-release.properties
  # Modify tracked file without staging
  printf 'modified' > "$TEST_FILE"

  run ./git-semver-release version
  assert_success
  assert_output --regexp '\.modified$'
}

@test "Pre-release tag does not affect stable version calculation" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Create another commit
  commit 'Second'
  # Create pre-release tag
  tag "v1.0.1-alpha"
  # Create another commit
  commit 'Third'

  run ./git-semver-release patch
  assert_success
  assert_output '1.0.1'
  run git tag --points-at HEAD
  assert_output --regexp '^v1\.0\.1$'
}

@test "Pre-release tag does not affect version command" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Create another commit
  commit 'Second'
  # Create pre-release tag
  tag "v1.0.1-alpha"
  # Create another commit
  commit 'Third'

  run ./git-semver-release version
  assert_success
  assert_output --regexp '^1\.0\.1-main\.2\.[0-9a-f]{7}$'
}

@test "Calculate version at lightweight release tag" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create lightweight release tag
  lightweight_tag "v1.0.0"

  run ./git-semver-release version
  assert_success
  assert_output '1.0.0'
}

@test "Calculate version with commits beyond lightweight release tag" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create lightweight release tag
  lightweight_tag "v1.0.0"
  # Create another commit
  commit 'Second'

  run ./git-semver-release version
  assert_success
  assert_output --regexp '^1\.0\.1-main\.1\.[0-9a-f]{7}$'
}

@test "Create patch release after lightweight release tag" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create lightweight release tag
  lightweight_tag "v1.0.0"
  # Create another commit
  commit 'Second'

  run ./git-semver-release patch
  assert_success
  assert_output '1.0.1'
  run git tag --points-at HEAD
  assert_output --regexp '^v1\.0\.1$'
}

@test "Conventional release scans only commits since lightweight release tag" {
  # Initialize Git repository
  initialize
  # A feat before the release must not affect the next bump
  commit 'feat: initial feature'
  # Create lightweight release tag
  lightweight_tag "v1.0.0"
  # Create a fix commit
  commit 'fix: typo'

  run ./git-semver-release conventional
  assert_success
  assert_output '1.0.1'
  run git tag --points-at HEAD
  assert_output --regexp '^v1\.0\.1$'
}

@test "Nearer lightweight release tag wins over older annotated release tag" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create annotated release tag
  tag "v1.0.0"
  # Create another commit
  commit 'Second'
  # Create lightweight release tag
  lightweight_tag "v1.1.0"
  # Create another commit
  commit 'Third'

  run ./git-semver-release version
  assert_success
  assert_output --regexp '^1\.1\.1-main\.1\.[0-9a-f]{7}$'
}

@test "Lightweight pre-release tag does not affect version command" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Create another commit
  commit 'Second'
  # Create lightweight pre-release tag
  lightweight_tag "v1.0.1-alpha"
  # Create another commit
  commit 'Third'

  run ./git-semver-release version
  assert_success
  assert_output --regexp '^1\.0\.1-main\.2\.[0-9a-f]{7}$'
}

@test "Default command without arguments behaves like version" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'

  run ./git-semver-release
  assert_success
  assert_output --regexp '^0\.1\.0-main\.1\.[0-9a-f]{7}$'
}

@test "--help prints usage and exits 0" {
  run ./git-semver-release --help
  assert_success
  assert_output --partial 'usage: git-semver-release'
}

@test "-h prints usage and exits 0" {
  run ./git-semver-release -h
  assert_success
  assert_output --partial 'usage: git-semver-release'
}

@test "--version prints VERSION and exits 0" {
  run ./git-semver-release --version
  assert_success
  assert_output 'dev'
}

@test "Fail on unknown command instead of falling back to version" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'

  run --separate-stderr ./git-semver-release pacth
  assert_failure 3
  assert_output ''
  assert_stderr --partial 'error: unknown command: pacth'
}

@test "Fail on unknown option instead of using it as the tag message" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'

  run --separate-stderr ./git-semver-release patch --dryrun
  assert_failure 3
  assert_stderr --partial 'error: unknown option: --dryrun'

  # Verify no tag was created
  run git tag
  assert_output ''
}

@test "Fail on unexpected extra argument" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'

  # An unquoted message splits into several arguments
  run --separate-stderr ./git-semver-release patch Release 1.0
  assert_failure 3
  assert_stderr --partial 'error: unexpected argument: 1.0'

  # Verify no tag was created
  run git tag
  assert_output ''
}

@test "Fail when --channel has no value" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'

  run --separate-stderr ./git-semver-release version --channel
  assert_failure 3
  assert_stderr --partial 'error: --channel requires a value'
}

@test "Report usage errors before checking for a Git repository" {
  run --separate-stderr ./git-semver-release pacth
  assert_failure 3
  assert_stderr --partial 'error: unknown command: pacth'
}

@test "Fail with explicit error on Bash older than 4" {
  # macOS ships Bash 3.2 as /bin/bash; other systems usually have Bash 4+
  if [[ ! -x /bin/bash ]] || /bin/bash -c '(( BASH_VERSINFO[0] >= 4 ))'; then
    skip '/bin/bash is not older than Bash 4'
  fi
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'

  run --separate-stderr /bin/bash ./git-semver-release version
  assert_failure 1
  assert_output ''
  assert_stderr --partial 'error: Bash 4 or newer is required'
}

@test "Push tag with --push flag for conventional release" {
  # Initialize bare remote repository
  env -u GIT_DIR -u GIT_WORK_TREE git init --bare tmp/remote
  # Initialize Git repository
  initialize
  git remote add origin "$PWD/tmp/remote"
  # Create conventional commit
  commit 'feat: initial feature'

  run --separate-stderr ./git-semver-release conventional --push
  assert_success
  assert_output '0.1.0'

  # Verify tag was pushed to remote
  run env -u GIT_DIR -u GIT_WORK_TREE git -C tmp/remote tag
  assert_output 'v0.1.0'

  # Verify branch commits were pushed to remote
  run env -u GIT_DIR -u GIT_WORK_TREE git -C tmp/remote rev-parse "$(git rev-parse HEAD)"
  assert_success
}

@test "Use custom pre_release_format with branch variable from config" {
  # Initialize Git repository
  initialize
  # Use a non-default branch name
  git checkout -b feature/login 2>/dev/null
  # Custom format using $branch
  printf 'pre_release_format=$branch$separator$commit_count$separator$commit_short_sha\n' > .git-semver-release.properties
  # Create initial commit
  commit 'Initial'

  run ./git-semver-release version
  assert_success
  assert_output --regexp '^0\.1\.0-feature-login\.1\.[0-9a-f]{7}$'
}

@test "Custom pre_release_format collapses empty separator slots" {
  # Initialize Git repository
  initialize
  # Custom format that intentionally leaves adjacent separators after rendering
  printf 'pre_release_format=$channel$separator$separator$dirty_indicator\n' > .git-semver-release.properties
  # Create initial commit
  commit 'Initial'

  run ./git-semver-release version
  assert_success
  assert_output '0.1.0-main'
}

@test "Use custom channel from config" {
  # Initialize Git repository
  initialize
  # Set channel in config
  printf 'channel=beta\n' > .git-semver-release.properties
  # Create initial commit
  commit 'Initial'

  run ./git-semver-release version
  assert_success
  assert_output --regexp '^0\.1\.0-beta\.1\.[0-9a-f]{7}$'
}

@test "Config ignores blank lines and comment lines" {
  # Initialize Git repository
  initialize
  # Set channel in config surrounded by a comment and blank lines
  printf '# Pre-release settings\n\nchannel=beta\n\n' > .git-semver-release.properties
  # Create initial commit
  commit 'Initial'

  run --separate-stderr ./git-semver-release version
  assert_success
  assert_output --regexp '^0\.1\.0-beta\.1\.[0-9a-f]{7}$'
  assert_stderr ''
}

@test "Config reads the last line without a trailing newline" {
  # Initialize Git repository
  initialize
  # The last line has no trailing newline
  printf 'tag_prefix=v\nchannel=beta' > .git-semver-release.properties
  # Create initial commit
  commit 'Initial'

  run ./git-semver-release version
  assert_success
  assert_output --regexp '^0\.1\.0-beta\.1\.[0-9a-f]{7}$'
}

@test "Default channel is the current branch name, normalized" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Switch to a branch whose name needs normalizing for SemVer
  git checkout -b feature/login 2>/dev/null

  run ./git-semver-release version
  assert_success
  assert_output --regexp '^0\.1\.0-feature-login\.1\.[0-9a-f]{7}$'
}

@test "Explicit --channel overrides the branch-name default" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'

  run ./git-semver-release version --channel rc
  assert_success
  assert_output --regexp '^0\.1\.0-rc\.1\.[0-9a-f]{7}$'
}

@test "Dirty release tag uses custom pre_release_format and collapses dotted dirty indicator" {
  # Initialize Git repository
  initialize
  # Configure a dirty indicator with repeated dots to exercise pre-release cleanup
  printf 'dirty_indicator=work..tree\npre_release_format=$channel$separator$dirty_indicator\n' > .git-semver-release.properties
  # Create initial commit
  commit 'Initial'
  # Create release tag
  tag "v1.2.3"
  # Dirty the working tree
  printf 'modified' > "$TEST_FILE"

  run ./git-semver-release version
  assert_success
  assert_output '1.2.4-main.work.tree'
}

@test "Calculate version at release tag with dirty tree" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create release tag
  tag "v1.2.3"
  # Dirty the working tree
  printf 'modified' > "$TEST_FILE"

  run ./git-semver-release version
  assert_success
  # A dirty tree is uncommitted work ahead of the release, so the projected
  # version bumps the patch just like committed work would.
  assert_output --regexp '^1\.2\.4-main\.dirty$'
}

@test "Fail with explicit error when describe output is unrecognized" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create a tag that matches the describe glob but fails the semver regex
  tag "v1.2.3.4"

  run --separate-stderr ./git-semver-release version
  assert_failure 6
  assert_stderr --partial 'unrecognized git describe output'
}

@test "Non-semver tag does not interfere with version calculation" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create a non-semver tag (would have been picked up by the loose glob)
  tag "v1.2"

  run ./git-semver-release version
  assert_success
  assert_output --regexp '^0\.1\.0-main\.1\.[0-9a-f]{7}$'
}

@test "Build-metadata tag does not interfere with version calculation" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Create another commit
  commit 'Second'
  # Create build-metadata tag (matches the release glob, not the regex)
  lightweight_tag "v1.0.1+build.7"

  run ./git-semver-release version
  assert_success
  assert_output --regexp '^1\.0\.1-main\.1\.[0-9a-f]{7}$'
}

@test "Conventional release ignores build-metadata tag as release anchor" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # A feat after the release must still count despite the build-metadata tag
  commit 'feat: add search'
  # Create build-metadata tag
  lightweight_tag "v1.0.1+build.7"
  # Create a fix commit
  commit 'fix: typo'

  run ./git-semver-release conventional
  assert_success
  assert_output '1.1.0'
}

@test "Auto-generated tag message includes changelog of commits since last release" {
  # Initialize Git repository
  initialize
  # Create initial commit and release
  commit 'Initial'
  tag "v0.0.0"
  # Create commits to be included in the changelog
  commit 'fix: null pointer'
  commit 'feat: add search'

  run ./git-semver-release patch
  assert_success

  run git tag -l --format='%(contents)' v0.0.1
  assert_output --partial 'Release 0.0.1'
  assert_output --partial '- feat: add search'
  assert_output --partial '- fix: null pointer'
}

@test "Fail explicit release when the tag cannot be created" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Tag v1.0.1 on another branch, so main still computes 1.0.1 as next patch
  git checkout -b other 2>/dev/null
  commit 'fix: other'
  tag "v1.0.1"
  git checkout main 2>/dev/null
  commit 'fix: main'

  run --separate-stderr ./git-semver-release patch
  assert_failure 8
  assert_output ''
  assert_stderr --partial "tag 'v1.0.1' already exists"
}

@test "Fail conventional release when the tag cannot be created" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Tag v1.0.1 on another branch, so main still computes 1.0.1 as next patch
  git checkout -b other 2>/dev/null
  commit 'fix: other'
  tag "v1.0.1"
  git checkout main 2>/dev/null
  commit 'fix: main'

  run --separate-stderr ./git-semver-release conventional
  assert_failure 8
  assert_output ''
  assert_stderr --partial "tag 'v1.0.1' already exists"
}

@test "Warn when no release tag is found in a shallow clone" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Create another commit
  commit 'fix: bug fix'
  # Simulate a depth-1 clone: history is cut at HEAD, hiding v1.0.0
  git rev-parse HEAD > tmp/.git/shallow

  run --separate-stderr ./git-semver-release version
  assert_success
  assert_output --regexp '^0\.1\.0-main\.1\.[0-9a-f]{7}$'
  assert_stderr --partial 'warning: no release tag found in a shallow clone'
}

@test "Refuse explicit release when no release tag is found in a shallow clone" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Create another commit
  commit 'fix: bug fix'
  # Simulate a depth-1 clone: history is cut at HEAD, hiding v1.0.0
  git rev-parse HEAD > tmp/.git/shallow

  run --separate-stderr ./git-semver-release patch
  assert_failure 8
  assert_stderr --partial 'error: no release tag found in a shallow clone'

  # Verify no tag was created
  run git tag
  assert_output 'v1.0.0'
}

@test "Refuse conventional release when no release tag is found in a shallow clone" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Create another commit
  commit 'fix: bug fix'
  # Simulate a depth-1 clone: history is cut at HEAD, hiding v1.0.0
  git rev-parse HEAD > tmp/.git/shallow

  run --separate-stderr ./git-semver-release conventional
  assert_failure 8
  assert_stderr --partial 'error: no release tag found in a shallow clone'

  # Verify no tag was created
  run git tag
  assert_output 'v1.0.0'
}

@test "Shallow clone that still contains the release tag calculates the version normally" {
  # Initialize Git repository
  initialize
  # Create initial commit
  commit 'Initial'
  # Create initial release tag
  tag "v1.0.0"
  # Create another commit
  commit 'fix: bug fix'
  # Simulate a depth-2 clone: history is cut at the release commit
  git rev-parse v1.0.0^{commit} > tmp/.git/shallow

  run --separate-stderr ./git-semver-release version
  assert_success
  assert_output --regexp '^1\.0\.1-main\.1\.[0-9a-f]{7}$'
  assert_stderr ''
}

initialize() {
  git init
  # Pin the branch name so the default channel (the branch name) is deterministic
  git symbolic-ref HEAD refs/heads/main
  git config user.name 'test'
  git config user.email 'test'
}

commit() {
  local name="$1"

  printf '%s' "$name" > "$TEST_FILE"
  git add .
  git commit -am "$name"
}

# Create an empty commit with a reproducible SHA: identity, dates, and content are
# fixed, so the SHA depends only on the message and the parent commit.
commit_with_sha() {
  local name="$1"
  local expected_short_sha="$2"

  GIT_AUTHOR_NAME='Test' GIT_AUTHOR_EMAIL='test@example.com' GIT_AUTHOR_DATE='1700000000 +0000' \
    GIT_COMMITTER_NAME='Test' GIT_COMMITTER_EMAIL='test@example.com' GIT_COMMITTER_DATE='1700000000 +0000' \
    git -c commit.gpgsign=false commit --allow-empty -m "$name"
  assert_equal "$(git rev-parse --short=7 HEAD)" "$expected_short_sha"
}

tag() {
  local name="$1"

  git tag --annotate "$name" --message "$name"
}

lightweight_tag() {
  local name="$1"

  git tag "$name"
}

# 1. Deprecations are removed in the next major release

- Status: Accepted
- Date: 2026-12-02
- Deciders: Ben Langfeld
- Issue: [powerhome/nitro-intelligence.rb#276](https://github.com/powerhome/nitro-intelligence.rb/issues/276)
- Related: [powerhome/nitro-intelligence.rb#264](https://github.com/powerhome/nitro-intelligence.rb/issues/264), [powerhome/nitro-intelligence.rb#266](https://github.com/powerhome/nitro-intelligence.rb/pull/266), [powerhome/nitro-intelligence.rb#265](https://github.com/powerhome/nitro-intelligence.rb/issues/265), whose [#269](https://github.com/powerhome/nitro-intelligence.rb/issues/269) deprecates matching on openai-ruby's error classes and [#274](https://github.com/powerhome/nitro-intelligence.rb/issues/274) stops it; NIP's [decision 2](https://github.com/powerhome/nitro-intelligence/blob/main/docs/operations/decisions/0002-conventional-commits-drive-nip-releases.md), which this builds on

This is the gem's first decision record. Records live in `docs/decisions/`, one per decision, named `NNNN-title.md`. NIP-wide decisions stay in the [parent repository](https://github.com/powerhome/nitro-intelligence/tree/main/docs/operations/decisions); this one covers only how this gem deprecates and removes its public API.

## Context

The gem deprecates through `NitroIntelligence.deprecator`, an `ActiveSupport::Deprecation` that the Railtie registers with each Rails host. A deprecation shows up in three places: a runtime warning (`deprecator.warn` or `deprecate`), a YARD `@deprecated` tag, and the deprecator's horizon, the version it is constructed with. Nothing says which release must remove a deprecation, or what a warning may promise. Three pieces of work are stuck on that:

- **Warnings that name a version go stale.** Four `Assistants` methods and two `Assistant` wrappers say "removed in 5.0", and the deprecator's horizon is `"5.0"`. When the openai-ruby 1.x upgrade briefly made the pending release 5.0.0, that release would have shipped the methods while their own warnings said they were gone ([#264](https://github.com/powerhome/nitro-intelligence.rb/issues/264)). The release became 4.4.0 instead, so "5.0" is accurate again, but only by chance. Under NIP's [decision 2](https://github.com/powerhome/nitro-intelligence/blob/main/docs/operations/decisions/0002-conventional-commits-drive-nip-releases.md), release-please picks the version from the commits at release time, so the author of a deprecation cannot know which version will remove it.
- **The release check needs a rule to enforce.** [#266](https://github.com/powerhome/nitro-intelligence.rb/pull/266) fails a release PR that ships deprecations it should have removed. Its review asks how to treat a horizon with no version (`Gem::Version.new` raises on one), and which deadline wins when 4.3.2 promised removal in 6.0 but 5.0 is the next major. Without a policy, every answer is a guess.
- **New deprecations need wording.** Step 1 of [#265](https://github.com/powerhome/nitro-intelligence.rb/issues/265) ([#269](https://github.com/powerhome/nitro-intelligence.rb/issues/269)) deprecates matching on openai-ruby's error classes, and its warnings have to say when that stops working.

## Decision

1. **Due at the next major.** A deprecation that has shipped in a release is removed in the first major release after it. It is never removed in a minor or patch release. A deprecation introduced in a major release is therefore due in the major after that one. This is what [Semantic Versioning](https://semver.org/spec/v2.0.0.html#how-should-i-handle-deprecating-functionality) asks, and what `lib/nitro_intelligence/deprecator.rb` already says in its comment.
2. **Runtime warnings compute the version; written text names none.** The deprecator's horizon is the major after the installed gem's own version, computed from `NitroIntelligence::VERSION` (`"5.0"` in any 4.x release), and runtime warnings interpolate it, so a caller sees the release that removes the code. `@deprecated` tags, guides and other text written at commit time can't compute anything, so they say the code "is removed in the next major release". Under rules 1 and 3 both are always exact. The computed version is worked out from the release that actually ships the deprecation, so it can't go stale whichever version release-please picks, even for a deprecation committed while `main` already holds an unreleased breaking change. The author never writes a version down.
3. **No carrying a deprecation past a major.** A major release does not ship a deprecation that an earlier release shipped. If deprecated code can't be removed when a major is due, either the major waits, or the deprecation is withdrawn in a minor release: the warning comes out and the API stays supported. Withdrawn code can be deprecated again later, which starts a new clock. There is no list of exceptions.
4. **One horizon.** No warning carries its own deadline: each names the shared deprecator horizon. A deprecation that covers part of a method, such as one keyword option, names that part in a stable form, such as `Client#run(legacy_id:)`, so the release check can match it from one release to the next.
5. **The release check enforces rules 1 and 3.** [#266](https://github.com/powerhome/nitro-intelligence.rb/pull/266)'s check fails a major release PR that still ships any deprecation the previous release shipped. It doesn't need to read versions from warning text. A deprecation added since the previous release is allowed through, so a major can introduce a shim that the next major removes.

## Consequences

**Easier**

- A warning stays true from the day it ships until the code is removed, and callers always know the deadline: a runtime warning names the version, and written text says the next major.
- [#266](https://github.com/powerhome/nitro-intelligence.rb/pull/266)'s check becomes one rule with no version parsing, no precedence between deadlines, and no allowlist to maintain.
- [#264](https://github.com/powerhome/nitro-intelligence.rb/issues/264) splits into two mechanical changes. Now, a `fix` computes the horizon, has the four `Assistants` warnings interpolate it, and rewords their `@deprecated` tags and the two `Assistant` wrappers'. In the next major, a `feat(assistants)!` removes them, with migration steps in `docs/ASSISTANTS.md`.
- [#269](https://github.com/powerhome/nitro-intelligence.rb/issues/269)'s warnings can be written now, along the lines of "`OpenAI::Errors::RateLimitError` is deprecated and stops matching in #{horizon}; rescue `NitroIntelligence::RateLimitError`", where `horizon` is the deprecator's.

**Harder, and accepted**

- **Majors gather work.** Every shipped deprecation is due in the same major, so a major can't be cut until all of them are ready to go. Once [#269](https://github.com/powerhome/nitro-intelligence.rb/issues/269) ships in a 4.x minor, the next major must also include [#274](https://github.com/powerhome/nitro-intelligence.rb/issues/274), which stops matching openai's error classes. That means nitro-web and transcripts have to rename their rescues before anyone ships a major, including [#240](https://github.com/powerhome/nitro-intelligence.rb/pull/240)'s breaking change to the default models. The upside is that consumers take one breaking release rather than several.
- **Withdrawing a deprecation is the only way to defer it,** and it can take two releases: a minor to withdraw it, and a later one to deprecate it again.
- **Written text names no version.** A caller reading "the next major release" in a `@deprecated` tag or guide has to look at the installed version, or the runtime warning, to know that means 5.0.
- **Runtime and written wording differ.** A warning says "removed in 5.0" where the tag on the same method says "removed in the next major release". Both are true, but they are two forms to keep consistent.

**To revisit**

- If majors stall because one deprecation holds up the rest, consider an explicit deferral recorded next to the release check. Each entry would give a reason and a target, and its warning would be reworded so it stays true.

## Alternatives considered

- **Warnings name a version written by hand, and that version is the deadline.** This is what the gem does today. Callers can plan around a number, but the number is a guess made before release-please decides the version, it goes stale when a major ships earlier or later than planned (#264), and the release check has to parse it and settle conflicts between deadlines.
- **Warnings name a version written by hand, but removal is still due at the next major.** The check stays simple, but whenever the two disagree, the warning breaks its own promise.
- **Warnings name no version, at runtime either.** Runtime warnings say "the next major release" too, and the horizon is that phrase. This is simplest and uniform, but it withholds from callers a number the gem can work out exactly.
- **Warnings say "a future major release", and removal is due when someone chooses.** This never goes stale, but callers get no deadline, and the check has nothing it can enforce.

# The nitro-web compatibility check

**Installs in nitro-web** is a commit status on the head of a pull request into `main`. A success means Bundler could update `nitro_intelligence` to the candidate on the sampled nitro-web default-branch revision. The release PR goes through the same check. [Proposal and historical examples](https://github.com/powerhome/nitro-intelligence.rb/issues/216)

## What contributors see

All outside contributors need a maintainer to approve each request workflow run on a fork PR, including runs triggered by later pushes. Before approving, review the dependency changes in that revision. Approval allows the verifier to check those requirements against nitro-web's private lockfile and publish the result on the PR. Anyone reading the pass/fail result can use it to infer information about nitro-web's dependency names or version constraints.

| Status | What to do |
| --- | --- |
| Pending | Follow the status link to the verifier run. |
| Success | This revision resolved. A push to the PR starts another check. |
| Failure, dependency conflict | Review the gemspec and Ruby requirements. Adjust them or coordinate a prerequisite nitro-web update with its maintainers. |
| Failure, unsupported metadata | Check that RubyGems can load the gemspec offline with the verifier's Ruby version and that it produces valid version and runtime dependency requirements for the `nitro_intelligence` Ruby-platform gem. |
| Error | A maintainer can rerun the verifier from the beginning. Repeated errors can indicate an App, toolchain, registry or lockfile-format change. |

An old status describes the snapshot at the time it ran. After a nitro-web dependency change, rerun the request workflow on the current open PR to sample the new snapshot. A PR that disables or skips its request workflow needs a run on its head before it can satisfy the rule.

## How the check works

When you open, reopen, or push to a PR targeting `main`, the check reads the gemspec at that commit. It uses nitro-web's Ruby and Bundler versions and a copy of its current lockfile to try updating `nitro_intelligence` to the proposed version.

The check assumes nitro-web can update exact pins and raise upper bounds on `nitro_intelligence` in its Gemfile and component gemspecs. For example, it can test version 5.0 even if nitro-web currently specifies `>= 2.2, < 5.0`. For `nitro_intelligence ~> 4.4`, the check keeps the `4.4` minimum and allows testing 5.0 even though `~> 4.4` normally excludes it. The proposed version must still satisfy minimum versions and explicit exclusions such as `!= 5.0.1`. From there, the update passes if Bundler can make it by changing only the lockfile. Other gems can change versions within their allowed ranges. If nitro-web would need to upgrade Ruby or edit another dependency requirement, the check reports a conflict. The result appears on the tested commit.

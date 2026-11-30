# Git documentation: git-check-ref-format
- Address: https://git-scm.com/docs/git-check-ref-format
- Publication date: living manual for the current Git release.
- Verification: from research report; matches prior knowledge.
- Claims: Branch names cannot contain spaces, control characters, `~ ^ : ? * [ \`, `..`, `@{`; no component may start with `.` or end in `.lock`; no leading, trailing, or doubled slash; no trailing dot; not the single character `@`. `--branch` also forbids a leading dash. Slash hierarchy such as `feat/login` is allowed.
- Summary: The hard syntax rules any branch naming convention must satisfy; validate with `git check-ref-format --branch`.
- Authority: high. The tool's own specification.

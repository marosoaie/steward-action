import Steward

/// A Dangerfile with one rule that opts in to review comments, for the
/// Steward workflow's check of them: a message on the first line the pull
/// request adds, which names that line as a code span, as Steward shows a
/// place, so the check can tell that the comment is where its finding is.
@main
struct OneReviewComment: Dangerfile {
    static var rules: [Rule] {
        Rule("First added line") { context in
            let added = context.git.diff.files.lazy.compactMap { file -> (path: String, line: Int)? in
                guard let path = file.header.newPath?.string,
                      let line = file.lines.first(where: { $0.info.kind == .addition })?.info.newNumber
                else { return nil }
                return (path, line)
            }
            guard let first = added.first else { return [] }
            return [
                .message(
                    "The pull request's first added line, at \(Markdown.codeSpan("\(first.path):\(first.line)")).",
                    at: Location(path: first.path, line: first.line)
                ),
            ]
        }
        .postingReviewComments()
    }
}

# commits.jq — the commits a review-thread reply names, by their hashes.
# Load with: jq -L <dir> 'include "commits"; ...'
#
# fidfab-pr-reply looks each up, and posts nothing while a reply that resolves its thread names one
# the branch lacks. named_commits, at the end, is what it calls; the definitions before it are regexes
# and the steps that read a reply's text with them.
#
# A word of seven to 64 hex digits is taken wherever it stands. Git takes four characters of a hash, but
# so short a word is a year or a count as well: it is taken only where the text says it is a commit
# ("Fixed in <id>", "commit <id>", a link's /commit/<id>), and needs a letter after a verb that does not
# say a fix is there ("deprecated in 2026", "raised by 4096").

# A note in parentheses after a commit ("<id> (2026 rows)"). It may have parentheses in it
# ("<id> (parse())"), three deep, and another note after it.
def inside: reduce range(3) as $depth ("[^()]*"; "[^()]*(?:\\(\(.)\\)[^()]*)*");
def note: "\\(\(inside)\\)";
def notes: "(?:\\s*\(note)[`*)\\]]*)*";
# A note that is a hash alone ("<id> (<id>)") is one of the list, not a note.
def alone: "\\([`*]*[0-9a-f]{4,64}[`*]*\\)";

# A list of commits ("Fixed in <id>, <id> (its tests) and commit <id>"): the words that say what its
# hashes are stand once, before the first, and hold for all of it but the notes.
def id: "[`*(\\[]*[0-9a-f]{4,64}(?![0-9a-z])[`*)\\]]*";
def next: "\(notes)(?:\\s*(?:[,;&+/]|\\b(?:and|or|plus|then|as well as)\\b(?:\\s+(?:in|by)\\b)?))+\\s*";
def list($item): "(\($item)(?:\(next)\($item))*(?:\(notes)\\s*\(alone))?)";

# A link to a commit is read as "commit <id>", with its text as a note ("[the fix](<url>/commit/<id>)"):
# one that is a hash alone ("[<id>](...)", "[commit <id>](...)") is then one of the list, beside the
# commit the link goes to. The rest of its URL can hold numbers and digests. A comma ends a bare URL,
# since the next commit of a list can follow it, but not one in <...>, which ends at its ">".
def links: gsub("(?<word>\\w)(?<link>\\[|<?https?://)"; "\(.word) \(.link)"; "i")
  | gsub("(?<link><https?://[^\\s()<>]*?/commits?/[0-9a-f]{4,64}(?:\\.(?:patch|diff))?)[?#][^\\s<>]*>"; "\(.link)>"; "i")
  | gsub("<?https?://[^\\s()]*?/commits?/(?<id>[0-9a-f]{4,64})(?![0-9a-z])(?:\\.(?:patch|diff)\\b)?(?:[?#][^\\s(),;]*)?(?:>(?!\\w))?"; "commit \(.id)"; "i")
  | gsub("\\[(?:[`*]*commits?[\\s:]+(?=[`*]*[0-9a-f]{4,64}[`*]*\\]))?(?<text>(?:[^\\[\\]]|\\[[^\\[\\]]*\\])*)\\]\\((?<commit>commit [0-9a-f]+)[^()]*\\)"; "\(.commit) (\(.text))"; "i");

# A bulleted or numbered list is read as one on a line, with a comma for each bullet but the first after
# the words before the list ("Fixed in:", then "- <id>" and "- <id>"), and once more with those words
# before each bullet, since the one above can end in any text ("- <id>: the parser", "- <id>."). A full
# stop goes before them there: they can begin with a hash that is none of the list ("Upstream: <id>", then
# "Fixed in:"), which a comma at the end of the bullet above would make one. The list goes on to the first
# line that is neither blank, indented nor a bullet.
def bullets: "(?:[-*+]|[0-9]{1,2}[.)])[ \\t]+" as $mark | "\\n[ \\t]*\($mark)" as $bullet
  | "(?<words>\\b(?:\\w+\\s+){0,2}(?:in|by|with|commits?)[*_:]*)\\s*" as $words
  | [., gsub("\($words)(?<list>\($bullet)[^\\n]*(?:\\s*\\n(?:[ \\t]|\($mark))[^\\n]*)*)"; .words as $w | .list | gsub($bullet; ". \($w) "); "i")]
  | unique[] | gsub("\($words)\($bullet)"; "\(.words) "; "i") | gsub($bullet; ", ");

# Each list, as [<words that say the fix is there>, <words that say it is a commit>, <the list>]; the
# second is null, as the first, after a verb that says neither ("deprecated in").
def lists: scan("(?i)\\b(?:((?:fixed|addressed|resolved|done)\\s+(?:in|by)[*_:]*\\s+)\(list("(?:[`*(\\[]*commits?[\\s:]+){0,2}\(id)"))|(?:(commits?[\\s:/]+)|(?:\\w+ed|done)\\s+(?:in|by|with)[*_:]*\\s+)\(list(id)))")
  | [.[0], .[2], .[1] // .[3]];
# ... and those in its notes, which need such words of their own.
def with_notes: ., (.[2] | scan(note) | lists | with_notes);
# A list without its notes.
def items: gsub("(?<item>\(id))(?:\\s*(?!\(alone))\(note)[`*)\\]]*)+"; .item; "i");

def words($length): scan("(?i)(?<![0-9a-z])[0-9a-f]{\($length)}(?![0-9a-z])");
def letter: test("[a-f]"; "i");

# Of a reply's text: {hash, fixed} for each word that may be a commit. "fixed" is whether the text says
# that the fix is there ("Fixed in <id>"), of seven characters with a letter or more ("fixed in
# 20261204", "addressed by added tests"), and not in a note, which can cite another repository.
def named_commits: [links | bullets | lists] as $lists
  | [$lists[] | select(.[0]) | .[2] | items | words("7,64") | select(letter)] as $fixed
  | [words("7,64"), (($lists[] | with_notes) as [$fix, $commit, $ids] | $ids | items | words("4,6") | select($fix or $commit or letter))]
  | unique[] | {hash: ., fixed: IN($fixed[])};

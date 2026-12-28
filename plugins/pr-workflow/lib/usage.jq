# usage.jq — pr-usage's reading of Claude Code's session logs, and its tables (#89).
# log_record:  one log's lines (jq -n -R) to one record of numbers; the only free text it keeps is the start folder.
# tables:      all records (jq -s) to the Markdown output. Definitions: specs/gh-89-token-cost/spec.md, section 4.

# Commands that write to GitHub or git, recognised by their words. The one list of them.
# Options between the words; only the named ones take the next word as their value. Each text can match in one way only
# (a value never starts with "-", a quote never counts as a bare character), or many options would take forever.
def word: "(\"[^\"\\n]*\"|'[^'\\n]*'|[^\"' \\t\\n])+";
def opts: "([ \\t]+(-[cCR]|--(repo|hostname|git-dir|work-tree|namespace|config-env))[ \\t]+(?!-)" + word + "|[ \\t]+-" + word + ")*[ \\t]+";
def writing_words:
  "(^|[^A-Za-z0-9_.-])("
  + "git" + opts + "(commit|push)"
  + "|gh" + opts + "(pr|issue)" + opts + "(create|comment|edit|close|reopen|review|merge|update-branch)"
  + "|gh" + opts + "label" + opts + "(create|edit)"
  + "|gh" + opts + "run" + opts + "rerun"
  + "|pr-(head-ready|gate|owner-post)[\"']?[ \\t]+post"
  + ")($|[^A-Za-z0-9_-])";
# gh api writes with a method other than GET, with fields or --input and no method, or with a GraphQL mutation.
# Quoted texts are taken out first, so that the call's own words decide: its endpoint, its method, its fields. (Between two quoted
# substitutions on one line this can take out the wrong part; the README names it.)
# A mutation's text may stand in a variable, so the whole command is searched for it.
def api_writes:
  test("(^|[^A-Za-z0-9_])mutation([^A-Za-z0-9_]|$)") as $mutation
  | [splits("(^|[^A-Za-z0-9_.-])gh[ \\t]+api(?=[ \\t])")][1:]
  | any(.[];
      (gsub("(?<o>-X|--method)(?<s>[ =\\t]*)[\"'](?<m>[A-Za-z]+)[\"']"; "\(.o)\(.s)\(.m)") | gsub("(?<s>[ \\t])[\"']graphql[\"']"; "\(.s)graphql")
        | gsub("\"(\\\\.|[^\"\\\\])*\"|'[^']*'"; "Q") | [splits("[|;&\\n]")][0] // "") as $call
      | if ($call | test("[ \\t]graphql([ \\t]|$)")) then $mutation
        elif ($call | test("[ \\t](-X|--method)[ =\\t]*[A-Za-z\"'$]")) then $call | test("[ \\t](-X|--method)[ =\\t]*GET\\b"; "i") | not
        else $call | test("[ \\t](-f|-F|--field|--raw-field|--input)([ =\\t]|[A-Za-z$])") end);
def writes: gsub("\\\\\\n"; " ") | test(writing_words) or api_writes;

def size: (.input_tokens // 0) + (.cache_creation_input_tokens // 0) + (.cache_read_input_tokens // 0);
def write_cost: (.cache_creation_input_tokens // 0) as $all | (.cache_creation.ephemeral_5m_input_tokens // 0) as $m5
  | 1.25 * $m5 + 2 * ([$all - $m5, 0] | max);
def cost: (.input_tokens // 0) + write_cost + 0.05 * (.cache_read_input_tokens // 0) + 5 * (.output_tokens // 0);
def seconds: if type == "string" then (.[0:19] + "Z" | try fromdateiso8601 catch null) else null end;
def text: if type == "string" then . elif type == "array" then [.[]? | if type == "object" then (.text // "") else tostring end | tostring] | join("\n") else "" end;

def acts: # a tool call that counts as an action of its turn
  .name as $n | (["Agent", "Skill", "Edit", "Write", "NotebookEdit", "SendMessage"] | index($n)) != null
  or ($n == "Bash" and ((.input.command // "") | tostring | writes or test("(^|[^A-Za-z0-9_.-])pr-session[\"']?[ \\t]")));

# A line whose fields don't have the types read below counts as broken, so it can't stop the rest of its log.
def object_or_none: . == null or type == "object";
def counts_ok: object_or_none and (. == null or all(.input_tokens, .cache_creation_input_tokens, .cache_read_input_tokens, .output_tokens,
    .ephemeral_5m_input_tokens; . == null or type == "number"));
def sane: type == "object" and all(.message, .attachment; object_or_none)
  and (.message.usage | counts_ok and (. == null or (.cache_creation | counts_ok)))
  and all(.message.content | arrays | .[] | objects | select(.type == "tool_use"); .input | object_or_none);

# A call that starts one of independent-review's reviewers, by the session or by one of its helpers (a review worker, #88).
def reviewer_call: .name == "Agent" and ((.input.subagent_type // "") | tostring | startswith("independent-review:"));
def count_reviewer($c): .reviewers += 1
  | (if (($c.input.description // "") | tostring | ascii_downcase | contains("secur")) then . else .rounds += 1 end);

def log_record:
  reduce (inputs | try fromjson catch "broken") as $d
    ({broken: 0, role: null, t0: null, cwd: null, start: null, reqs: {}, order: [], turns: [], reviewers: 0, rounds: 0, budget: null,
      write_id: null, other_model: false, asked: false};
    if ($d | sane | not) then .broken += 1
    else
      (if .t0 == null and ($d.timestamp | type) == "string" then .t0 = $d.timestamp else . end)
      | (if .cwd == null and ($d.cwd | type) == "string" then .cwd = $d.cwd else . end)
      | if $d.type == "agent-setting" then
          (if .role == null then .role = (($d.agentSetting | strings | capture("^(pr-workflow:)?pr-(?<r>author|intake|orchestrator)$") | .r) // null) else . end)
        elif $d.type == "assistant" and (($d.message | type) == "object") and $d.message.model != "<synthetic>" then
          ($d.message.usage // {}) as $u | (($d.message.id // "") | tostring) as $id
          | if $sub == false and $d.isSidechain == true then . else
              (if ($u | size) > 0 then
                (if .reqs[$id] == null then .order += [$id] | .reqs[$id] = {first: ($d.timestamp | seconds), turn: ((.turns | length) - 1)} else . end)
                | .reqs[$id] += {size: ($u | size), cost: ($u | cost), wcost: ($u | write_cost), wrote: ($u.cache_creation_input_tokens // 0),
                    read: ($u.cache_read_input_tokens // 0), last: ($d.timestamp | seconds)}
                | (if (($d.message.model // "") | tostring | test("^claude-opus-5-[56]($|[^0-9])")) then . else .other_model = true end)
              else . end)
              | if $sub then reduce ($d.message.content | arrays | .[] | objects | select(.type == "tool_use" and reviewer_call)) as $c (.; count_reviewer($c))
                else
                  reduce ($d.message.content | arrays | .[] | objects | select(.type == "tool_use")) as $c (.;
                    (if ($c | reviewer_call) then count_reviewer($c) else . end)
                    | (if .write_id == null and .reqs[$id] != null and $c.name == "Bash" and (($c.input.command // "") | tostring | writes) then .write_id = $id else . end)
                    | (if (.turns | length) > 0 and .turns[-1].act == false and ($c | acts) then .turns[-1].act = true else . end))
                end
            end
        elif $sub then .
        elif $d.type == "user" and $d.isSidechain != true and (($d.message | type) == "object") then
          $d.message.content as $c
          | if ($c | type) == "array" and any($c[]; type == "object" and .type == "tool_result") then .
            else ($c | text) as $t
              | if $d.isMeta == true or ($t | startswith("Base directory for this skill")) then .
                else
                  (if .asked == false then .asked = true | .start = ([$t | scan("(?m)^start: (lean|full)$") | .[0]] | last) else . end)
                  | .turns += [{act: false, woken: (($t | startswith("<task-notification")) or ($t[0:400] | test("<(cross-session|agent)-message[ >]")))}]
                end
            end
        elif $d.type == "attachment" and .budget == null and $d.attachment.hookEvent? == "PostToolBatch" then
          .budget = ([($d.attachment | (.stdout?, .content?) | if type == "array" then ([.[] | strings] | join("\n")) else . end | strings)
            | capture("pr-workflow: context at [0-9]+ tokens, [0-9]+% of the (?<b>[0-9]+)-token budget") | .b | tonumber] | first)
        else . end
    end)
  | . as $r | [.order[] as $i | $r.reqs[$i]] as $q
  | {broken, other_model, requests: ($q | length), cost: ([$q[].cost] | add // 0),
      reviewers, rounds}
    + if $sub then {} else {
        role, day: ((.t0 // "")[0:10]), cwd, start, budget, first: ($q[0].size // null), largest: ([$q[].size] | max),
        at_write: (if .write_id == null then null else .reqs[.write_id].size end),
        idle: ([range(1; $q | length) as $i | $q[$i] | select(.wrote > 40000 and .read < 0.3 * .size and .first != null and $q[$i - 1].last != null
                 and .first - $q[$i - 1].last > 3300) | .wcost] | {n: length, cost: (add // 0)}),
        quiet: ([range(0; $r.turns | length) as $t | $r.turns[$t] | select(.woken and .act == false) | [$q[] | select(.turn == $t) | .cost]
                 | select(length > 0) | add] | {n: length, cost: (add // 0)})
      } end;

# Output.
def median: sort | if length == 0 then null elif length % 2 == 1 then .[length / 2 | floor] else (.[length / 2 - 1] + .[length / 2]) / 2 end;
def mean: if length == 0 then null else add / length end;
def group: tostring | [while(length > 0; .[:-3]) | .[-3:]] | reverse | join(",");
def int: if . == null then "–" else round | if . < 0 then "-" + (-. | group) else group end end;
def one: if . == null then "–" else (. * 100 | round) as $n | "\($n / 100 | floor).\(($n % 100) + 100 | tostring | .[1:])" end;
def pct($of): if $of == 0 then "–" else (100 * . / $of | round | tostring) + "%" end;
def row($name; cells): "| \($name) | " + ([cells] | join(" | ")) + " |";

# Input: {counted: [records with .sub: [subagent records]], short, unreadable, broken}.
def tables($since; $until):
  .counted as $all
  | (reduce $all[] as $r ({}; .[$r.role] += [$r])) as $by
  | ["orchestrator", "intake", "author"] as $roles
  | def rs: . as $k | $by[$k] // [];
    def total: [.[] | .cost + .sub_cost] | add // 0;
    ($all | total) as $flow
  | "PR flow usage, sessions started from \($since)" + (if $until == "" then "" else " to \($until)" end) + " (UTC)",
    "",
    (if ($all | length) == 0 then "No session found."
     else
      "| | Orchestrator | Intake | Author |", "|---|---|---|---|",
      row("Sessions (lean, full, not stated)"; $roles[] | rs | "\(length) (\([.[] | select(.start == "lean")] | length), \([.[] | select(.start == "full")] | length), \([.[] | select(.start == null)] | length))"),
      row("First request, median"; $roles[] | rs | [.[].first] | median | int),
      row("At the first write, median"; $roles[] | rs | [.[].at_write | numbers] | median | int),
      row("Largest, median"; $roles[] | rs | [.[].largest] | median | int),
      row("Share of the cost"; $roles[] | rs | total | pct($flow)),
      row("Cost per session, median, thousands"; $roles[] | rs | [.[] | (.cost + .sub_cost) / 1000] | median | int),
      row("Subagents, share of the role's cost"; $roles[] | rs | total as $t | [.[].sub_cost] | add // 0 | pct($t)),
      row("Reviewers per session, mean"; $roles[] | rs | [.[].reviewers] | mean | one),
      row("Review rounds per session, mean"; $roles[] | rs | [.[].rounds] | mean | one),
      row("Idle rewrites (share of cost)"; $roles[] | rs | total as $t | "\([.[].idle.n] | add // 0) (\([.[].idle.cost] | add // 0 | pct($t)))"),
      row("Turns without action (share of cost), estimate"; $roles[] | rs | total as $t | "\([.[].quiet.n] | add // 0) (\([.[].quiet.cost] | add // 0 | pct($t)))"),
      "",
      "Intakes that started lean and reached the stop level (half of the context budget):",
      "",
      ([$all[] | select(.role == "intake" and .start == "lean" and .budget != null)] | group_by(.budget)
       | if length == 0 then "None yet."
         else
          row("Context budget"; .[] | .[0].budget | int), "|---|" + (map("---|") | join("")),
          row("Sessions"; .[] | length),
          row("Room after the start, mean"; .[] | (.[0].budget / 2) as $stop | [.[].at_write | numbers | $stop - .] | mean | int),
          row("Left out of the room: no writing command"; .[] | [.[] | select(.at_write == null)] | length),
          row("Sessions with a review round"; .[] | [.[] | select(.rounds > 0)] | length),
          row("Review rounds in those, mean"; .[] | [.[].rounds | select(. > 0)] | mean | one)
         end)
     end),
    "",
    "Sizes are tokens. Cost is in input tokens, at the price ratios of Claude Opus 5.5 and 5.6: input 1, cache write 2 (1 hour) or 1.25 (5 minutes), cache read 0.05, output 5."
      + (([$all[] | select(.other_model)] | length) as $o | if $o > 0 then " \($o) counted sessions also used another model, counted at the same ratios." else "" end),
    "Left out: \(.short) sessions with five requests or fewer. Couldn't read: \(.unreadable) logs or log folders, \(.broken) lines.";

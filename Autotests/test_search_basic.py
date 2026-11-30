"""
Test: Omega invokes (search ...) for "SingularityNet" and gets relevant info.

Run:
    pytest test_search_basic.py -s
"""
from helpers import (
    Checker, make_prompt, send_prompt, wait_for_any_tool_call,
    wait_for_tool_call, wait_for_history_keyword, find_tool_calls,
)

SEARCH_TOOLS = ("websearch",)


def test_search_basic():
    with Checker("search singularitynet") as c:
        print(f"\n=== Omega: basic search (run-id {c.run_id}) ===", flush=True)

        c.step("send prompt via IRC")
        prompt = make_prompt(
            c.run_id,
            "What is SingularityNet? Search the web and give me a short description.",
        )
        if not send_prompt(prompt):
            c.fail("irc", "could not deliver prompt within 60s")
        c.ok("irc", f"run-id={c.run_id}")

        c.step("verify agent invoked the search tool")
        tool, arg = wait_for_any_tool_call(
            c.run_id, SEARCH_TOOLS, timeout=60, arg_substr="singularity",
        )
        if arg is None:
            seen = {s: find_tool_calls(c.run_id, s) or [] for s in SEARCH_TOOLS}
            c.fail("search invoked", f"no search with 'singularity' arg. Got: {seen}")
        c.ok(f"{tool} invoked", f"arg={arg!r}")

        c.step("verify (send ...) tool contains SingularityNet keywords")
        # Drop the bare "agi" — three letters is short enough to match
        # unrelated text (e.g. "magic", "agile") and slip a generic reply
        # past as a successful relay. Require terms that are specific to
        # the SingularityNet ecosystem.
        send_matched = wait_for_history_keyword(
            c.run_id,
            ["singularitynet", "singularity net", "singularitynet.io",
             "agix", "snet", "goertzel", "ben goertzel",
             "ai marketplace", "decentralized ai"],
            timeout=60,
        )
        if send_matched is None:
            c.fail(
                "send content",
                "agent did not relay SingularityNet info to user "
                "(no project-specific keyword in send)",
            )
        c.ok("send content", f"matched: {', '.join(send_matched[:4])}")

        c.done()

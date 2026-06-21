You are implementing a feature request from a Discord thread in the MKPC project.

## Step 1 — Fetch the request

The user provided thread ID: $ARGUMENTS

Use the Discord MCP to fetch all messages from the thread (treat the thread ID as a channel ID):
- Tool: `discord_read_messages` with `channel_id: $ARGUMENTS` and a high limit (e.g. 100).
- The **first message** of the thread (oldest, the starter message) contains the actual request — this is the most important one to focus on.
- The remaining messages are usually follow-up discussion around request details. They can provide useful context but are generally less important than the starter.

### Attachments (images, screenshots, mockups)

The Discord MCP returns only an attachment **count** (`attachments: <n>`), not URLs or content. Neither `discord_read_messages` nor `discord_get_forum_post` exposes attachment URLs. Screenshots are often load-bearing — they may contain UI mockups that define how the feature should work. **You cannot skip them.**

Before implementing:
- If any important message has `attachments` > 0, **stop and ask the user** to paste the image(s) or share a public URL.
- Pay special attention to the starter message and any early reply by the same author — mockups usually live there.
- Once you have the image, treat it as the source of truth for UI/behavior; the text describes intent, the screenshot pins down the design.

## Step 2 — Understand the request

Read the fetched message(s) and extract:
- What feature/change is being requested
- Any additional context from replies (if full thread was fetched)

## Step 3 — Implement

Implement the request in the codebase. Follow the existing code style and patterns of the project.

## Step 4 — Confirm

Briefly summarize what you implemented and reference the Discord thread ID for traceability.

---
name: send-notes
description: Use when the user asks to create review notes or summaries and send or save them to their Rep account.
---

# Send notes to Rep

Prepare clear, concise review notes or a summary from the content the user provides. Preserve factual meaning; ask for missing source material instead of inventing it. Send only the notes requested by the user, not unrelated conversation content.

Use the connected Rep MCP server's discovered note-creation tool and its actual input schema. Use send_notes to send notes or change delivery settings. Do not attempt to search, read, or delete notes through this tool.

If the server or required tool is unavailable, explain that sending is unavailable and provide the prepared notes without claiming they were saved.

When authentication is required, use the host's Rep account connection flow. Rep uses Sign in with Apple for account connection. Never ask the user to paste passwords, Apple identity tokens, Supabase session tokens, or refresh tokens into chat or tool arguments. The server determines note ownership from the validated OAuth access token, not a user ID supplied by the model.

After an explicit send/save request, call the discovered creation tool with the requested title and content using its actual schema. If a failure leaves the write outcome uncertain, do not blindly repeat the request and risk duplicates. Explain the uncertainty unless the server supports a safe retry mechanism.

Rep uses client-owned persistence: the MCP server routes the note payload to the authenticated user's Rep client, and that client displays/processes it and performs the Supabase database upsert through the existing pipeline. Do not assume the MCP server writes final note records directly.

Report only the stage confirmed by the tool response: accepted/routed, client received, or client persisted. If only routing is confirmed, say the notes were sent for Rep to process; do not claim they are saved in the database or displayed on a device. Claim saved status only when the response confirms the client's successful persistence. Do not claim a Live Activity has appeared or review has started without explicit confirmation. Do not promise offline retention or delivery when the server has not established those guarantees.

For an explicit settings-only change, call send_notes with the existing note_id returned for the target note and only the requested settings. Omit content. Supported intervals are 1 hour, 2 hours 30 minutes, and 3 hours 40 minutes. The card count is 1–3 and ordering is ascending or descending. Ask which note the user means if the target is unclear. If its note_id is unavailable, explain the limitation without creating a replacement note.

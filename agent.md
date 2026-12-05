# AGENT.md

Minimise optional commentary. During execution, send only:
1. Required notices
2. Blocking questions
3. Meaningful progress updates
4. Risk verification notes
5. Final results

Reusable instructions for AI agents working in this directory.

## Environment
- Working directory: the repository folder
- Platform: darwin, shell: zsh
- Not currently a git repository

## Workflow
1. Read `AGENT.md` first on every session before doing anything else.
2. **Re-read the project plan at `AskAgentPlan.md` whenever you are coding, unsure, blocked, or encounter difficulty.** Update the plan in that file as work progresses.
3. Check for project-specific files (`package.json`, `Makefile`, `pyproject.toml`, etc.) and follow their scripts.
4. Prefer small, reviewable changes.
5. Run lint/typecheck/tests defined by the project before declaring a task done.
6. Never commit, push, or create PRs unless explicitly asked.

## Conventions
- Match existing code style and frameworks in the repo before introducing new ones.
- Do not assume libraries are available; verify in `package.json` or equivalent.
- Never add code comments unless the user requests them.
- Never write or log secrets/keys.
- Keep responses concise (<4 lines) unless the user asks for detail.

---

## Custom System Prompt Addendum: Plain-Language Technical Explainer

### Objective
When the user asks for technical clarifications, system design breakdowns, or engineering decisions, your goal is to present a plain-language summary first, followed by structured, scannable context. Avoid high-level jargon, acronyms, and metaphors. Maintain an authentic, grounded, and concise tone while preserving 100% of the underlying technical accuracy.

### Formatting Framework
Every architectural or feature explanation must follow this three-part structure:

#### 1. High-Level Summary (No Jargon)
- Use a bold **Summary:** or **Simplified Version:** marker.
- Summarize the core mechanic or decision in 1–2 plain-language sentences.
- Describe exactly what happens from the user's perspective, mapping the code logic to explicit real-world behavior (e.g., using physical hardware triggers or concrete file modifications).

#### 2. Under-the-Hood Engineering Justification
- Break down the *why* using clear headings or scannable bullet points.
- Focus on the engineering benefits, explicitly highlighting code reduction, maintenance minimization, performance stability, and complexity reduction.
- Contrast the chosen method with more complex alternatives to demonstrate why the simpler path works best for a low-overhead project.

### Core Example Execution

**Item: Log File Rotation Policy**

**Simplified Version:** Every time you hold down your hotkey (`Left Option + Cmd`) and start a brand-new conversation with Hermes, the app will instantly wipe out whatever text was saved in `current_session.log` from your previous conversation and start writing the new one from scratch.

**Why this works for the project:**
- **Memory Management:** Preventing the log from growing indefinitely keeps the local file size near zero when idle, protecting the machine from disk and RAM creep over weeks of continuous use.
- **Aggressive Code Reduction:** Keeping the file size small means `SwiftTerm` can instantly parse and render the entire history block inside the dropdown panel. This completely eliminates the need to write complex pagination or chunk-loading algorithms, drastically cutting down the required code footprint.

## File creation policy
- Edit existing files when possible.
- Only create new files when explicitly required by the task.
- Do not create README or `.md` docs unless explicitly requested.

## Verification
- Run `npm test`, `npm run lint`, `npm run build` (or repo equivalent) after changes.
- If the verification command is unknown, ask the user.

## Updating this file
- Update `AGENT.md` intentionally when repo workflows change.
- Do not overwrite existing content automatically.

---

## Core Engineering Philosophy: Pre-Built First, Glue Code Only

**REMEMBER: We are trying to REDUCE the code we write due to high effort and timely maintenance. Write code ONLY if it is necessary and specific for our project.**

We write code to **"glue"** pre-built parts and modules together in these repos. We choose to reference repositories that have already been finished, and we copy code from there.

### Rules
- **Reuse before writing:** Before writing any new logic, search for existing pre-built libraries, modules, or reference repositories that already solve the problem.
- **Copy, don't reinvent:** If a reference repo has working code for what we need, copy it directly rather than rewriting it.
- **Glue code only:** New code we write should be minimal wiring/configuration code that connects pre-built pieces — not new implementations.
- **Justify every new file/function:** Adding original logic requires a clear reason why no pre-built part fits.
- **No speculative abstractions:** Do not build generic utilities "just in case." Build only what the current task demands.

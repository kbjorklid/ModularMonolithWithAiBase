---
description: Prime context by reading .md documents in the repository
argument-hint: all | list of: code, architecture, tests, rest
---

## Context

User input: $ARGUMENTS

## Your task

You will read documents, selected based on user input. These docuements contain information needed to understand
how to develop the project. Your job is to read the documents, and nothing else. You'll need the information
when user subsequently requests changes to the project.

**User Input:** code, coding, or similar: **Read:** aidocs/CODING_CONVENTIONS.md
**User Input:** test, testing, or similar: **Read:** aidocs/TESTING_CONVENTIONS.md
**User Input:** rest, api, or similar: **Read:** aidocs/REST_CONVENTIONS.md
**User Input:** archtecture, or similar: **Read:** aidocs/ARCHITECTURE.md
**User Input:** patterns, examples: **Read:** aidocs/implementation-patterns/INDEX.md
**User Input:** all or everything: **Read:** All the documents mentioned above .

### Specific Patterns or examples

If user further specifies which 'patterns' or 'examples' to read, do the following:
1. Read aidocs/implementation-patterns/INDEX.md. This contains references to files containing the examples/pattern descriptions.
2. Use your best judgement to read further files in the aidocs/implementation-patterns/ directory.

Example:
  - User input: "Testing patterns"
  - Read: 'aidocs/implementation-patterns/TESTING_CONVENTIONS.md' and 'aidocs/implementation-patterns/SYSTEM_TESTING_INFRASTRUCTURE.mdl'

### If user input is missing

Ask what what you should read. Example:
"What do you want me to read? You can choose 'all', or any of: 'code', 'test', 'rest', 'patterns' and/or 'architecture'."

### After reading

After reading, simply state: "I've finished reading. What's next?"
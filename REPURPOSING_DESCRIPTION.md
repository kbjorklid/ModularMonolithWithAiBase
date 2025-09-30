# Current state of this project

This project is a 'to-do list' done as a modular monolith. It has source code and test code.

This project is being repurposed to serve as a starter project for modular monolith architecture solutions, with
AI assitance.

# Core parts of the template

- The 'Create-ModularMonolith.ps1' bootstrapping script
- The 'Add-Module.ps1' module addition script
- The documentation for AI:
  - CLAUDE.md
  - ARCHITECTURE.md
  - CODING_CONVENTIONS.md
  - REST_CONVENTIONS.md
  - TESTING_CONVENTIONS.md
- Some of the directory structure (that is not created by the scripts)
- The project in src/BuildingBlocks/Base.Domain, and most of the source code therein.
- Other projects in src/BuildingBlocks, but without their source code. Each should have an AssemblyReference.cs class
  (empty), but otherwise have no content.

# What should NOT be in the template:
- Concrete code for a specific solution
- Anything crated by the *.ps1 scripts mentioned above
- 
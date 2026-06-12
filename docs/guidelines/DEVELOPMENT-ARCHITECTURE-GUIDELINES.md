# Critical Development and Architecture Guidelines and Standards

## Core Development Philosophy

- **Keep It Simple**: Strive for solutions that are as simple as possible but no simpler. Always prefer efficient, **elegant designs** and straightforward solutions over unmotivated complexity, overengineering and speculative "future-proofing" (avoid YAGNI). Simple solutions are easier to understand, maintain, and debug.
- **Single Responsibility & Separation of Concerns**: Each module, class, or service should have one well-defined responsibility.
- **Loose Coupling & High Cohesion**: Design components to be as **independent (loosely coupled)** as possible while keeping related functionality grouped (high cohesion).
- **Dependency Inversion**: Depend on abstractions, not concrete implementations.
- **DRY (Don't Repeat Yourself)**: Avoid duplicating code or logic. Balance DRY with simplicity.
- **Avoid Premature Optimization**: First ensure the code is **clear and correct**, then optimize based on evidence.
- **No Broken Windows**: Fix small problems before they spread.

## Architectural Considerations

- **Consider Existing Patterns First**: Check if the problem can be solved with established patterns or existing architecture in the project.
- **Evaluate Trade-offs**: For any important decision, weigh multiple approaches and their pros/cons.
- **Modularity and Decoupling**: Break the system into well-defined, self-contained modules with clean interfaces.
- Avoid major architectural changes to working features unless explicitly instructed

## Coding Guidelines

- Write **clean, understandable code** with descriptive names and consistent style
- Keep functions/classes focused; short and modular is best
- Follow **SOLID** principles
- Document only when necessary: explain "why," not obvious "what"
- Log significant operations and errors. Handle exceptions consistently
- Use the simplest solution that meets the requirements
- Avoid code duplication - check for existing similar functionality first
- Write tests for critical functionality
- Keep source code files focused on a single concern/responsibility
- Keep frameworks/libraries up to date and remove unused dependencies

## Workflow Patterns

- Use **version control** with clear commits
- Work in **increments**. Break down tasks into smaller, verifiable steps
- Focus only on code relevant to the task
- Preferably create tests BEFORE implementation (TDD)
- Always use up-to-date documentation to ensure use of correct APIs
- Delegate repetitive subtasks to sub-agents or automation

## Dependency Management

- Add dependencies only if necessary and after checking alternatives
- Always use the _latest stable_ versions of dependencies
- Prefer lightweight, well-established libraries
- **NEVER** add dependencies without first establishing a clear need

## COMMON PITFALLS TO AVOID

- **NEVER** create duplicate files with version numbers or suffixes
- **NEVER** modify core frameworks without explicit instruction
- **NEVER** create a new branch unless explicitly instructed to do so

### Progressive disclosure patterns

`SKILL.md` serves as an overview that points Claude to detailed materials as needed, like a table of contents in an onboarding guide. For an explanation of how progressive disclosure works, see [How Skills work](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/overview#how-skills-work) in the overview.

**Practical guidance:**

* Keep the `SKILL.md` body under 500 lines for optimal performance.
* Split content into separate files when approaching this limit.
* Use the following patterns to organize instructions, code, and resources effectively.

#### Visual overview: From simple to complex

A basic Skill starts with just a `SKILL.md` file containing metadata and instructions:

<Frame>
  ![Simple SKILL.md file showing YAML frontmatter and markdown body](https://platform.claude.com/docs/images/agent-skills-simple-file.svg)

  * A simple SKILL.md file
  * File
    * pdf/SKILL.md
    * Parts of the file, from top to bottom
      * YAML Frontmatter
        * \---
        * name: PDF Processing
        * description: Comprehensive PDF toolkit for extracting text and tables, merging/splitting documents, and filling-out forms.
        * \---
      * Markdown
        * \## Overview
        * This guide covers essential PDF processing operations using Python libraries and command-line tools. For advanced features, JavaScript
        * libraries, and detailed examples, see ./reference.md. If you need to fill out a PDF form, read ./forms.md and follow its instructions.
        * \## Quick Start
        * \`\`\`python
        * from pypdf import PdfReader, PdfWriter
        * \# Read a PDF
        * reader = PdfReader("document.pdf")
        * print(f"Pages: \{len(reader.pages)}")
        * \# Extract text
        * text = ""
        * for page in reader.pages:
        * text += page.extract\_text()
        * \`\`\`
</Frame>

As your Skill grows, you can bundle additional content that Claude loads only when needed:

<Frame>
  ![Bundling additional reference files such as reference.md and forms.md.](https://platform.claude.com/docs/images/agent-skills-bundling-content.svg)

  * Bundling additional content
  * Files
    * pdf/SKILL.md
      * Parts of the file, from top to bottom
        * YAML Frontmatter
          * \---
          * name: PDF Processing
          * description: Comprehensive PDF toolkit for extracting text and
          * tables, merging/splitting documents, and filling-out forms.
          * \---
        * Markdown
          * \## Overview
          * This guide covers essential PDF processing operations using Python
          * libraries and command-line tools. For advanced features,
          * JavaScript libraries, and detailed examples, see ./reference.md.
          * If you need to fill out a PDF form, read ./forms.md and follow its
          * instructions.
          * \## Quick Start
          * \`\`\`python
          * from pypdf import PdfReader, PdfWriter
          * \# Read a PDF
          * reader = PdfReader("document.pdf")
          * print(f"Pages: \{len(reader.pages)}")
          * \# Extract text
          * text = ""
          * for page in reader.pages:
          * text += page.extract\_text()
          * \`\`\`
          * The highlighted path ./reference.md refers to the file pdf/reference.md
          * The highlighted path ./forms.md refers to the file pdf/forms.md
    * pdf/reference.md
      * Contents of the file
        * \# PDF Processing Advanced Reference
        * This document contains advanced PDF processing features,
        * detailed examples, and additional libraries not covered
        * in the main skill instructions.
        * \## pypdfium2 Library (Apache/BSD License)
        * \### Overview
        * pypdfium2 is a Python binding for PDFium (Chromium's PDF
        * library). It's excellent for fast PDF rendering, image
        * generation, and serves as ...
    * pdf/forms.md
      * Contents of the file
        * If you need to fill out a PDF form, first check to see
        * if the PDF has fillable form fields. Run this script
        * from this file's directory:
        * \`python scripts/check\_fillable\_fields \<file.pdf>\`,
        * and depending on the result go to either the "Fillable
        * fields" or "Non-fillable fields" and follow those
        * instructions.
        * \# Fillable fields
        * If the PDF has fillable form fields:
        * \- Run this script from this file's directory:
        * \`python scripts/extract\_form\_field\_info.py \<input.pdf>
        * \<fields.json>\`.
        * ...
</Frame>

The complete Skill directory structure might look like this:

* `pdf/`

  * `SKILL.md`: Main instructions (loaded when triggered)

  * `FORMS.md`: Form-filling guide (loaded as needed)

  * `reference.md`: API reference (loaded as needed)

  * `examples.md`: Usage examples (loaded as needed)

  * `scripts/`

    * `analyze_form.py`: Utility script (run, not loaded)
    * `fill_form.py`: Form filling script
    * `validate.py`: Validation script

#### Pattern 1: High-level guide with references

````markdown
---
name: pdf-processing
description: Extracts text and tables from PDF files, fills forms, and merges documents. Use when working with PDF files or when the user mentions PDFs, forms, or document extraction.
---

# PDF Processing

## Quick start

Extract text with pdfplumber:
```python
import pdfplumber
with pdfplumber.open("file.pdf") as pdf:
    text = pdf.pages[0].extract_text()
```

## Advanced features

**Form filling**: See [FORMS.md](FORMS.md) for complete guide
**API reference**: See [REFERENCE.md](REFERENCE.md) for all methods
**Examples**: See [EXAMPLES.md](EXAMPLES.md) for common patterns
````

Claude loads `FORMS.md`, `REFERENCE.md`, or `EXAMPLES.md` only when needed.

#### Pattern 2: Domain-specific organization

For Skills with multiple domains, organize content by domain to avoid loading irrelevant context. When a user asks about sales metrics, Claude only needs to read sales-related schemas, not finance or marketing data. This keeps token usage low and context focused.

* `bigquery-skill/`

  * `SKILL.md` (overview and navigation)

  * `reference/`

    * `finance.md` (revenue, billing metrics)
    * `sales.md` (opportunities, pipeline)
    * `product.md` (API usage, features)
    * `marketing.md` (campaigns, attribution)

````markdown SKILL.md
# BigQuery Data Analysis

## Available datasets

**Finance**: Revenue, ARR, billing → See [reference/finance.md](reference/finance.md)
**Sales**: Opportunities, pipeline, accounts → See [reference/sales.md](reference/sales.md)
**Product**: API usage, features, adoption → See [reference/product.md](reference/product.md)
**Marketing**: Campaigns, attribution, email → See [reference/marketing.md](reference/marketing.md)

## Quick search

Find specific metrics using grep:

```bash
grep -i "revenue" reference/finance.md
grep -i "pipeline" reference/sales.md
grep -i "api usage" reference/product.md
```
````

#### Pattern 3: Conditional details

Show basic content and link to advanced content:

```markdown
# DOCX Processing

## Creating documents

Use docx-js for new documents. See [DOCX-JS.md](DOCX-JS.md).

## Editing documents

For simple edits, modify the XML directly.

**For tracked changes**: See [REDLINING.md](REDLINING.md)
**For OOXML details**: See [OOXML.md](OOXML.md)
```

Claude reads `REDLINING.md` or `OOXML.md` only when the user needs those features.

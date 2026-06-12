#!/usr/bin/env python3
"""
sync_notion_help.py

Syncs Notion help pages to local HelpContent.swift and Xcode Assets.

Usage:
  python3 sync_notion_help.py --import    # Pull from Notion -> update local files
  python3 sync_notion_help.py --export    # Push local HelpContent.swift -> Notion

Notion Page Authoring Guide (for --import):
  Each page in the database represents a HelpTopic.
  Page structure:
    [image block]     <- slide image (uploaded or embedded)
    [paragraph block] <- slide description text
    [image block]     <- next slide image
    [paragraph block] <- next slide description
    [paragraph block] <- text-only slide (no image)
  
  The script pairs each image block with the immediately following paragraph block.
  A standalone paragraph block (not following an image) becomes a text-only slide.

Database Properties required per page:
  - title (title)     : Display title of the topic
  - id (rich_text)    : Unique identifier, e.g. "help-file-open"
  - summary (rich_text): One-line summary shown in the topic header
  - order (rich_text) : Numeric string controlling sort order
"""

import os
import re
import sys
import json
import urllib.request
import urllib.error

# ---------------------------------------------------------------------------
# Path configuration
# ---------------------------------------------------------------------------

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
IOS_DIR = os.path.dirname(SCRIPT_DIR)
HELP_SWIFT_PATH = os.path.join(IOS_DIR, "Taption/Core/Common/Help/HelpContent.swift")
ASSETS_HELP_DIR = os.path.join(IOS_DIR, "Taption/Assets.xcassets/HelpImages")
ENV_PATH_IOS = os.path.join(IOS_DIR, ".env")
ENV_PATH_ROOT = os.path.join(os.path.dirname(IOS_DIR), ".env")

# ---------------------------------------------------------------------------
# Environment loading
# ---------------------------------------------------------------------------

def load_env():
    """Loads environment variables from .env files if present."""
    for env_path in [ENV_PATH_IOS, ENV_PATH_ROOT]:
        if os.path.exists(env_path):
            with open(env_path, "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if not line or line.startswith("#"):
                        continue
                    if "=" in line:
                        key, val = line.split("=", 1)
                        os.environ[key.strip()] = val.strip().strip('"').strip("'")
            print(f"Loaded environment variables from: {env_path}")
            break

def get_required_env(key):
    """Retrieves an environment variable or exits with an error."""
    val = os.environ.get(key)
    if not val:
        print(f"Error: Environment variable '{key}' is not set.")
        print("Please configure it in a .env file or export it in your shell.")
        sys.exit(1)
    return val

# ---------------------------------------------------------------------------
# Notion API helpers
# ---------------------------------------------------------------------------

def notion_api_request(endpoint, method="GET", data=None, token=None):
    """Sends a request to the Notion API using standard urllib."""
    url = f"https://api.notion.com/v1{endpoint}"
    headers = {
        "Authorization": f"Bearer {token}",
        "Notion-Version": "2022-06-28",
        "Content-Type": "application/json"
    }

    req = urllib.request.Request(url, headers=headers, method=method)

    if data is not None:
        json_data = json.dumps(data).encode("utf-8")
        req.data = json_data

    try:
        with urllib.request.urlopen(req) as response:
            return json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        error_body = e.read().decode("utf-8")
        print(f"[-] Notion API Request Failed: {method} {endpoint}")
        print(f"[-] HTTP Status: {e.code} {e.reason}")
        print(f"[-] Error Details: {error_body}")
        raise e

def get_page_property_text(properties, name):
    """Safely extracts plain text from a Notion rich text property."""
    prop = properties.get(name, {})
    prop_type = prop.get("type")
    if prop_type == "rich_text":
        texts = prop.get("rich_text", [])
        return "".join([t.get("plain_text", "") for t in texts])
    elif prop_type == "title":
        texts = prop.get("title", [])
        return "".join([t.get("plain_text", "") for t in texts])
    elif prop_type == "number":
        return prop.get("number")
    return ""

# ---------------------------------------------------------------------------
# Image asset management
# ---------------------------------------------------------------------------

def ensure_help_images_dir():
    """Creates the HelpImages asset directory if it doesn't exist."""
    os.makedirs(ASSETS_HELP_DIR, exist_ok=True)

def asset_name_for(topic_id, slide_index):
    """Returns the deterministic asset name for a slide image."""
    safe_id = topic_id.replace("-", "_")
    return f"help_{safe_id}_{slide_index}"

def imageset_dir_for(asset_name):
    """Returns the path to the .imageset directory for an asset."""
    return os.path.join(ASSETS_HELP_DIR, f"{asset_name}.imageset")

def generate_imageset_contents_json(filename):
    """Generates the Contents.json for an Xcode image asset."""
    return {
        "images": [
            {
                "idiom": "universal",
                "filename": filename,
                "scale": "1x"
            }
        ],
        "info": {
            "version": 1,
            "author": "xcode"
        }
    }

def download_image_to_asset(image_url, asset_name):
    """
    Downloads image_url and saves it into Xcode Assets as asset_name.
    Returns asset_name on success, None on failure.
    """
    imageset_dir = imageset_dir_for(asset_name)
    os.makedirs(imageset_dir, exist_ok=True)

    # Determine extension from URL
    url_path = image_url.split("?")[0]
    ext = os.path.splitext(url_path)[-1].lower()
    if ext not in (".png", ".jpg", ".jpeg", ".gif", ".webp"):
        ext = ".png"

    image_filename = f"{asset_name}{ext}"
    image_path = os.path.join(imageset_dir, image_filename)

    try:
        req = urllib.request.Request(image_url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(req, timeout=30) as response:
            with open(image_path, "wb") as f:
                f.write(response.read())
        print(f"    [+] Downloaded image: {image_filename}")
    except Exception as e:
        print(f"    [-] Failed to download image from {image_url}: {e}")
        return None

    # Write Contents.json
    contents = generate_imageset_contents_json(image_filename)
    contents_path = os.path.join(imageset_dir, "Contents.json")
    with open(contents_path, "w", encoding="utf-8") as f:
        json.dump(contents, f, indent=2)

    return asset_name

def extract_image_url_from_block(block):
    """
    Extracts the download URL from a Notion image block.
    Handles both file-type and external-type image blocks.
    """
    image_data = block.get("image", {})
    block_type = image_data.get("type")
    if block_type == "file":
        return image_data.get("file", {}).get("url")
    elif block_type == "external":
        return image_data.get("external", {}).get("url")
    return None

def extract_plain_text_from_block(block):
    """Extracts plain text from a paragraph (or similar) block."""
    for key in ("paragraph", "heading_1", "heading_2", "heading_3", "callout", "quote"):
        if key in block:
            rich_text = block[key].get("rich_text", [])
            return "".join([t.get("plain_text", "") for t in rich_text]).strip()
    return ""

# ---------------------------------------------------------------------------
# Parsing HelpContent.swift (for export)
# ---------------------------------------------------------------------------

def parse_local_help():
    """Parses local HelpContent.swift and returns structured help data."""
    if not os.path.exists(HELP_SWIFT_PATH):
        print(f"Error: HelpContent.swift not found at {HELP_SWIFT_PATH}")
        sys.exit(1)

    with open(HELP_SWIFT_PATH, "r", encoding="utf-8") as f:
        content = f.read()

    # Find static let topics: [HelpTopic] = [ ... ]
    start_match = re.search(r"static let topics: \[HelpTopic\] = \[", content)
    if not start_match:
        print("Error: Could not find 'static let topics' array start in HelpContent.swift")
        sys.exit(1)

    start_idx = start_match.end()
    end_match = re.search(r"\s+static var topicTitles:", content)
    if not end_match:
        print("Error: Could not find 'static var topicTitles' in HelpContent.swift")
        sys.exit(1)

    end_idx = end_match.start()
    topics_block = content[start_idx:end_idx]

    topic_pattern = re.compile(
        r'topic\(\s*id:\s*"([^"]+)",\s*title:\s*"([^"]+)",\s*summary:\s*"([^"]+)",\s*slides:\s*\[([\s\S]*?)\]\s*\)',
        re.MULTILINE
    )

    slide_pattern = re.compile(
        r'\(\s*imageName:\s*(?:"([^"]+)"|nil),\s*description:\s*"([^"]+)"\s*\)',
        re.MULTILINE
    )

    topics = []
    order = 1
    for match in topic_pattern.finditer(topics_block):
        topic_id = match.group(1)
        title = match.group(2)
        summary = match.group(3)
        slides_text = match.group(4)

        slides = []
        for s_match in slide_pattern.finditer(slides_text):
            img = s_match.group(1)
            desc = s_match.group(2)
            slides.append({
                "imageName": img,
                "description": desc
            })

        topics.append({
            "id": topic_id,
            "title": title,
            "summary": summary,
            "slides": slides,
            "order": order
        })
        order += 1

    return topics

# ---------------------------------------------------------------------------
# Writing HelpContent.swift
# ---------------------------------------------------------------------------

def write_local_help(topics):
    """Generates HelpContent.swift content with the provided topics and writes it back."""
    if not os.path.exists(HELP_SWIFT_PATH):
        print(f"Error: HelpContent.swift not found at {HELP_SWIFT_PATH}")
        sys.exit(1)

    with open(HELP_SWIFT_PATH, "r", encoding="utf-8") as f:
        content = f.read()

    new_topics_list = []
    for topic in topics:
        slides_str_list = []
        for slide in topic["slides"]:
            img_val = f'"{slide["imageName"]}"' if slide["imageName"] else "nil"
            slides_str_list.append(
                f'                (\n'
                f'                    imageName: {img_val},\n'
                f'                    description: "{slide["description"]}"\n'
                f'                )'
            )

        slides_joint = ",\n".join(slides_str_list)

        topic_str = (
            f'        topic(\n'
            f'            id: "{topic["id"]}",\n'
            f'            title: "{topic["title"]}",\n'
            f'            summary: "{topic["summary"]}",\n'
            f'            slides: [\n'
            f'{slides_joint}\n'
            f'            ]\n'
            f'        )'
        )
        new_topics_list.append(topic_str)

    new_topics_content = "\n" + ",\n".join(new_topics_list) + "\n    ]"

    start_match = re.search(r"static let topics: \[HelpTopic\] = \[", content)
    if not start_match:
        print("Error: Could not find 'static let topics' start marker in HelpContent.swift")
        sys.exit(1)

    end_match = re.search(r"\s+static var topicTitles:", content)
    if not end_match:
        print("Error: Could not find 'static var topicTitles' end marker in HelpContent.swift")
        sys.exit(1)

    replaced_content = content[:start_match.end()] + new_topics_content + content[end_match.start():]

    with open(HELP_SWIFT_PATH, "w", encoding="utf-8") as f:
        f.write(replaced_content)

    print(f"[+] Successfully updated: {HELP_SWIFT_PATH}")

# ---------------------------------------------------------------------------
# Notion Import Logic (new: image block + paragraph pairs)
# ---------------------------------------------------------------------------

def parse_slides_from_blocks(blocks, topic_id):
    """
    Parses Notion page block children into HelpSlide data.
    
    Authoring convention:
      - image block + immediately following paragraph -> one slide (image + text)
      - standalone paragraph (not following an image) -> text-only slide
      - heading/callout/quote -> treated as text-only slide
      
    Returns list of dicts: [{imageName, description}]
    """
    slides = []
    i = 0
    slide_image_index = 0

    while i < len(blocks):
        block = blocks[i]
        block_type = block.get("type", "")

        if block_type == "image":
            image_url = extract_image_url_from_block(block)
            # Look ahead for a paragraph to pair with this image
            description = ""
            if i + 1 < len(blocks):
                next_block = blocks[i + 1]
                next_type = next_block.get("type", "")
                if next_type in ("paragraph", "heading_1", "heading_2", "heading_3", "callout", "quote"):
                    description = extract_plain_text_from_block(next_block)
                    i += 1  # consume the paired paragraph

            if not description:
                description = f"Slide {slide_image_index + 1}"

            # Download image
            asset_name = None
            if image_url:
                candidate_name = asset_name_for(topic_id, slide_image_index)
                asset_name = download_image_to_asset(image_url, candidate_name)
                if asset_name:
                    slide_image_index += 1

            slides.append({
                "imageName": asset_name,
                "description": description
            })

        elif block_type in ("paragraph", "heading_1", "heading_2", "heading_3", "callout", "quote", "bulleted_list_item", "numbered_list_item"):
            # Text-only slide
            text = extract_plain_text_from_block(block)
            if not text:
                # fallback for bulleted_list_item etc.
                rich_text = (
                    block.get("bulleted_list_item", {}).get("rich_text") or
                    block.get("numbered_list_item", {}).get("rich_text") or
                    []
                )
                text = "".join([t.get("plain_text", "") for t in rich_text]).strip()

            if text:
                slides.append({
                    "imageName": None,
                    "description": text
                })

        i += 1

    return slides

def import_from_notion(token, database_id):
    """Imports help data from the Notion database and writes it locally."""
    ensure_help_images_dir()

    print("[*] Querying database from Notion...")
    query_res = notion_api_request(f"/databases/{database_id}/query", "POST", token=token)
    pages = query_res.get("results", [])

    topics = []
    for page in pages:
        page_id = page.get("id")
        props = page.get("properties", {})

        topic_id = get_page_property_text(props, "id")
        title = get_page_property_text(props, "title")
        summary = get_page_property_text(props, "summary")
        order = get_page_property_text(props, "order")

        if not topic_id or not title:
            print(f"[-] Skipping empty/invalid page: Page ID {page_id}")
            continue

        try:
            order_num = int(order) if order is not None else 99
        except (ValueError, TypeError):
            order_num = 99

        print(f"[*] Fetching blocks for topic: {title} (ID: {topic_id})...")

        # Fetch block children
        children_res = notion_api_request(f"/blocks/{page_id}/children", "GET", token=token)
        blocks = children_res.get("results", [])

        slides = parse_slides_from_blocks(blocks, topic_id)

        # If no slides parsed from new format, fallback is empty slides
        if not slides:
            print(f"    [!] No slides found for topic {topic_id} - using empty slides")

        topics.append({
            "id": topic_id,
            "title": title,
            "summary": summary,
            "slides": slides,
            "order": order_num
        })

    topics.sort(key=lambda x: x["order"])

    print(f"\n[+] Reconstructed {len(topics)} topics from Notion.")
    write_local_help(topics)
    print("[+] Done. Review HelpContent.swift and commit the updated assets.")

# ---------------------------------------------------------------------------
# Notion Export Logic (push local -> Notion)
# ---------------------------------------------------------------------------

def build_notion_properties(topic):
    """Builds Notion page properties for a HelpTopic."""
    return {
        "title": {
            "title": [{"text": {"content": topic["title"]}}]
        },
        "id": {
            "rich_text": [{"text": {"content": topic["id"]}}]
        },
        "summary": {
            "rich_text": [{"text": {"content": topic["summary"]}}]
        },
        "order": {
            "rich_text": [{"text": {"content": str(topic["order"])}}]
        }
    }

def build_notion_children(topic):
    """
    Builds page children blocks representing HelpSlides.
    Text-only slides -> paragraph block.
    Image slides -> note about local asset name (Notion cannot upload binary files).
    """
    children = []
    summary = topic.get("summary", "").strip()
    if summary:
        children.append({
            "object": "block",
            "type": "paragraph",
            "paragraph": {
                "rich_text": [{"type": "text", "text": {"content": summary}}]
            }
        })

    for slide in topic.get("slides", []):
        img_name = slide["imageName"] or "nil"
        desc = slide["description"]

        if slide["imageName"]:
            # Indicate the local asset name in a callout
            children.append({
                "object": "block",
                "type": "callout",
                "callout": {
                    "rich_text": [{"type": "text", "text": {"content": f"[asset: {img_name}] {desc}"}}],
                    "icon": {"type": "emoji", "emoji": "🖼️"}
                }
            })
        else:
            children.append({
                "object": "block",
                "type": "paragraph",
                "paragraph": {
                    "rich_text": [{"type": "text", "text": {"content": desc}}]
                }
            })

    return children

def clean_page_children(page_id, token):
    """Deletes all existing block children of a page to prepare for overwrite."""
    children_res = notion_api_request(f"/blocks/{page_id}/children", "GET", token=token)
    for block in children_res.get("results", []):
        block_id = block.get("id")
        notion_api_request(f"/blocks/{block_id}", "DELETE", token=token)

def export_to_notion(token, database_id):
    """Exports local help data to the Notion database."""
    print("[*] Parsing local HelpContent.swift...")
    local_topics = parse_local_help()
    print(f"[+] Found {len(local_topics)} help topics locally.")

    print("[*] Fetching existing database rows from Notion...")
    query_res = notion_api_request(f"/databases/{database_id}/query", "POST", token=token)
    existing_pages = query_res.get("results", [])

    existing_map = {}
    for page in existing_pages:
        props = page.get("properties", {})
        topic_id = get_page_property_text(props, "id")
        if topic_id:
            existing_map[topic_id] = page.get("id")

    print(f"[+] Found {len(existing_map)} matching items already in Notion.")

    for topic in local_topics:
        topic_id = topic["id"]
        properties = build_notion_properties(topic)
        children = build_notion_children(topic)

        if topic_id in existing_map:
            page_id = existing_map[topic_id]
            print(f"[*] Updating existing topic: {topic['title']} (ID: {topic_id})...")
            notion_api_request(f"/pages/{page_id}", "PATCH", data={"properties": properties}, token=token)
            clean_page_children(page_id, token)
            if children:
                notion_api_request(f"/blocks/{page_id}/children", "PATCH", data={"children": children}, token=token)
            print(f"[+] Updated: {topic['title']}")
        else:
            print(f"[*] Creating new topic: {topic['title']} (ID: {topic_id})...")
            notion_api_request("/pages", "POST", data={
                "parent": {"database_id": database_id},
                "properties": properties,
                "children": children
            }, token=token)
            print(f"[+] Created: {topic['title']}")

    print("\n[+] Notion database sync complete (Export)!")

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def main():
    if len(sys.argv) < 2 or sys.argv[1] not in ["--import", "--export"]:
        print("Usage: python3 sync_notion_help.py [--import | --export]")
        print("  --import : Pull from Notion DB -> update local HelpContent.swift + Assets")
        print("  --export : Push local HelpContent.swift -> seed Notion DB")
        sys.exit(1)

    mode = sys.argv[1]

    load_env()

    notion_token = get_required_env("NOTION_API_KEY")
    database_id = get_required_env("NOTION_DATABASE_ID")

    if mode == "--export":
        export_to_notion(notion_token, database_id)
    elif mode == "--import":
        import_from_notion(notion_token, database_id)

if __name__ == "__main__":
    main()

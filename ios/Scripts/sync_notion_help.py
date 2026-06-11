#!/usr/bin/env python3
import os
import re
import sys
import json
import urllib.request
import urllib.error

# Path configuration
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
IOS_DIR = os.path.dirname(SCRIPT_DIR)
HELP_SWIFT_PATH = os.path.join(IOS_DIR, "Taption/Core/Common/Help/HelpContent.swift")
ENV_PATH_IOS = os.path.join(IOS_DIR, ".env")
ENV_PATH_ROOT = os.path.join(os.path.dirname(IOS_DIR), ".env")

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

# --- Parsing HelpContent.swift ---

def parse_local_help():
    """Parses local HelpContent.swift and returns structured help data."""
    if not os.path.exists(HELP_SWIFT_PATH):
        print(f"Error: HelpContent.swift not found at {HELP_SWIFT_PATH}")
        sys.exit(1)
        
    with open(HELP_SWIFT_PATH, "r", encoding="utf-8") as f:
        content = f.read()
        
    # Extract topics array content
    # Find static let topics: [HelpTopic] = [ ... ]
    start_match = re.search(r"static let topics: \[HelpTopic\] = \[", content)
    if not start_match:
        print("Error: Could not find 'static let topics' array start in HelpContent.swift")
        sys.exit(1)
        
    # Find content between static let topics: [HelpTopic] = [ and static var topicTitles:
    start_idx = start_match.end()
    end_match = re.search(r"\s+static var topicTitles:", content)
    if not end_match:
        print("Error: Could not find 'static var topicTitles' in HelpContent.swift")
        sys.exit(1)
        
    end_idx = end_match.start()
    
    # Extract just the array declaration block
    topics_block = content[start_idx:end_idx]
    
    # Parse individual topics
    # topic(id: "...", title: "...", summary: "...", slides: [...], notionPageURL: "...")
    topic_pattern = re.compile(
        r'topic\(\s*id:\s*"([^"]+)",\s*title:\s*"([^"]+)",\s*summary:\s*"([^"]+)",\s*slides:\s*\[([\s\S]*?)\](?:,\s*notionPageURL:\s*(?:"([^"]+)"|nil))?\s*\)',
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
        notion_url = match.group(5)
        
        slides = []
        for s_match in slide_pattern.finditer(slides_text):
            img = s_match.group(1) # None if nil, string if matched
            desc = s_match.group(2)
            slides.append({
                "imageName": img, # None or String
                "description": desc
            })
            
        topics.append({
            "id": topic_id,
            "title": title,
            "summary": summary,
            "slides": slides,
            "notionPageURL": notion_url,
            "order": order
        })
        order += 1
        
    return topics

# --- Formatting HelpContent.swift ---

def write_local_help(topics):
    """Generates HelpContent.swift content with the provided topics and writes it back."""
    if not os.path.exists(HELP_SWIFT_PATH):
        print(f"Error: HelpContent.swift not found at {HELP_SWIFT_PATH}")
        sys.exit(1)
        
    with open(HELP_SWIFT_PATH, "r", encoding="utf-8") as f:
        content = f.read()
        
    # Construct the new topics block
    new_topics_list = []
    for topic in topics:
        slides_str_list = []
        for slide in topic["slides"]:
            img_val = f'"{slide["imageName"]}"' if slide["imageName"] else "nil"
            # Standard indentation is 20 spaces for slide inner fields in original file
            slides_str_list.append(
                f'                (\n'
                f'                    imageName: {img_val},\n'
                f'                    description: "{slide["description"]}"\n'
                f'                )'
            )
        
        slides_joint = ",\n".join(slides_str_list)
        
        url_part = ""
        if topic.get("notionPageURL"):
            url_part = f',\n            notionPageURL: "{topic["notionPageURL"]}"'
            
        topic_str = (
            f'        topic(\n'
            f'            id: "{topic["id"]}",\n'
            f'            title: "{topic["title"]}",\n'
            f'            summary: "{topic["summary"]}",\n'
            f'            slides: [\n'
            f'{slides_joint}\n'
            f'            ]{url_part}\n'
            f'        )'
        )
        new_topics_list.append(topic_str)
        
    new_topics_content = "\n" + ",\n".join(new_topics_list) + "\n    ]"
    
    # Locate where to replace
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

# --- Notion Sync Logic ---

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
    """Builds page children blocks representing HelpSlides plus a top summary paragraph."""
    children = []
    summary = topic.get("summary", "").strip()
    if summary:
        children.append({
            "object": "block",
            "type": "paragraph",
            "paragraph": {
                "rich_text": [
                    {
                        "type": "text",
                        "text": {"content": summary}
                    }
                ]
            }
        })
    for slide in topic.get("slides", []):
        img_name = slide["imageName"] if slide["imageName"] else "nil"
        bullet_text = f"[{img_name}] {slide['description']}"
        children.append({
            "object": "block",
            "type": "bulleted_list_item",
            "bulleted_list_item": {
                "rich_text": [
                    {
                        "type": "text",
                        "text": {"content": bullet_text}
                    }
                ]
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
    
    # 1. Fetch existing pages in the Notion database
    print("[*] Fetching existing database rows from Notion...")
    query_res = notion_api_request(f"/databases/{database_id}/query", "POST", token=token)
    existing_pages = query_res.get("results", [])
    
    # Map existing page id by their custom topic 'id' property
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
            # Update properties
            notion_api_request(f"/pages/{page_id}", "PATCH", data={"properties": properties}, token=token)
            # Update content blocks (clean and append)
            clean_page_children(page_id, token)
            if children:
                notion_api_request(f"/blocks/{page_id}/children", "PATCH", data={"children": children}, token=token)
            print(f"[+] Updated: {topic['title']}")
        else:
            print(f"[*] Creating new topic: {topic['title']} (ID: {topic_id})...")
            # Create page with properties and children
            notion_api_request(f"/pages", "POST", data={
                "parent": {"database_id": database_id},
                "properties": properties,
                "children": children
            }, token=token)
            print(f"[+] Created: {topic['title']}")
            
    print("\n[+] Notion database sync complete (Export)!")

def import_from_notion(token, database_id):
    """Imports help data from the Notion database and writes it locally."""
    print("[*] Querying database from Notion...")
    # Get all pages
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
        
        # Validation
        if not topic_id or not title:
            print(f"[-] Skipping empty/invalid page: Page ID {page_id}")
            continue
            
        # Standardize order (if empty, default to 99)
        try:
            order_num = int(order) if order is not None else 99
        except (ValueError, TypeError):
            order_num = 99
            
        print(f"[*] Fetching slides for topic: {title} (ID: {topic_id})...")
        
        # Fetch block children to reconstruct slides
        children_res = notion_api_request(f"/blocks/{page_id}/children", "GET", token=token)
        slides = []
        for block in children_res.get("results", []):
            if block.get("type") == "bulleted_list_item":
                text_content = block.get("bulleted_list_item", {}).get("rich_text", [])
                plain_text = "".join([t.get("plain_text", "") for t in text_content]).strip()
                
                # Check for pattern [image_name] Description text
                match = re.match(r"^\[(.*?)\]\s*(.*)$", plain_text)
                if match:
                    img_name = match.group(1).strip()
                    desc = match.group(2).strip()
                    
                    # 'nil' indicates no image
                    image_name_val = None if img_name.lower() in ("nil", "") else img_name
                    slides.append({
                        "imageName": image_name_val,
                        "description": desc
                    })
                else:
                    # Fallback to no-image slide if not matching the format
                    slides.append({
                        "imageName": None,
                        "description": plain_text
                    })
                    
        public_url = page.get("public_url")
        page_url = page.get("url", "")
        notion_page_url = None
        if public_url:
            notion_page_url = public_url
        elif re.match(r"^https?://([^.]+\.)?notion\.site/", page_url):
            notion_page_url = page_url
            
        topics.append({
            "id": topic_id,
            "title": title,
            "summary": summary,
            "slides": slides,
            "notionPageURL": notion_page_url,
            "order": order_num
        })
        
    # Sort topics by 'order'
    topics.sort(key=lambda x: x["order"])
    
    # Write back to file
    print(f"[+] Reconstructed {len(topics)} topics from Notion.")
    write_local_help(topics)

# --- Main Entrypoint ---

def main():
    if len(sys.argv) < 2 or sys.argv[1] not in ["--import", "--export"]:
        print("Usage: python3 sync_notion_help.py [--import | --export]")
        print("  --import : Update local HelpContent.swift from Notion DB")
        print("  --export : Seed/Update Notion DB from local HelpContent.swift")
        sys.exit(1)
        
    mode = sys.argv[1]
    
    # Load env variables
    load_env()
    
    notion_token = get_required_env("NOTION_API_KEY")
    database_id = get_required_env("NOTION_DATABASE_ID")
    
    if mode == "--export":
        export_to_notion(notion_token, database_id)
    elif mode == "--import":
        import_from_notion(notion_token, database_id)

if __name__ == "__main__":
    main()

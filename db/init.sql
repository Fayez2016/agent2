--
-- PostgreSQL database dump
--


-- Dumped from database version 18.3
-- Dumped by pg_dump version 18.3

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: collected_events; Type: TABLE; Schema: public; Owner: hermes
--

CREATE TABLE public.collected_events (
    id integer NOT NULL,
    domain character varying(64) DEFAULT 'linux'::character varying NOT NULL,
    host_target character varying(128) NOT NULL,
    alert_type character varying(128) NOT NULL,
    severity character varying(32) DEFAULT 'warning'::character varying NOT NULL,
    payload jsonb DEFAULT '{}'::jsonb NOT NULL,
    received_at timestamp with time zone DEFAULT now(),
    batch_id character varying(128),
    processed_at timestamp with time zone,
    status character varying(32) DEFAULT 'PENDING'::character varying
);


ALTER TABLE public.collected_events OWNER TO hermes;

--
-- Name: collected_events_id_seq; Type: SEQUENCE; Schema: public; Owner: hermes
--

CREATE SEQUENCE public.collected_events_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE public.collected_events_id_seq OWNER TO hermes;

--
-- Name: collected_events_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: hermes
--

ALTER SEQUENCE public.collected_events_id_seq OWNED BY public.collected_events.id;


--
-- Name: conversation_messages; Type: TABLE; Schema: public; Owner: hermes
--

CREATE TABLE public.conversation_messages (
    id integer NOT NULL,
    thread_id character varying(64),
    role character varying(32) NOT NULL,
    content text NOT NULL,
    intermediate_steps jsonb DEFAULT '[]'::jsonb,
    created_at timestamp with time zone DEFAULT now()
);


ALTER TABLE public.conversation_messages OWNER TO hermes;

--
-- Name: conversation_messages_id_seq; Type: SEQUENCE; Schema: public; Owner: hermes
--

CREATE SEQUENCE public.conversation_messages_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE public.conversation_messages_id_seq OWNER TO hermes;

--
-- Name: conversation_messages_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: hermes
--

ALTER SEQUENCE public.conversation_messages_id_seq OWNED BY public.conversation_messages.id;


--
-- Name: conversation_threads; Type: TABLE; Schema: public; Owner: hermes
--

CREATE TABLE public.conversation_threads (
    thread_id character varying(64) NOT NULL,
    title text NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);


ALTER TABLE public.conversation_threads OWNER TO hermes;

--
-- Name: domain_agents; Type: TABLE; Schema: public; Owner: hermes
--

CREATE TABLE public.domain_agents (
    id integer NOT NULL,
    key_name character varying(100) NOT NULL,
    display_name character varying(150) NOT NULL,
    domain_category character varying(50) NOT NULL,
    description text,
    model_provider character varying(50) DEFAULT 'openrouter'::character varying,
    model_name character varying(100) DEFAULT 'qwen/qwen-2.5-72b-instruct'::character varying,
    system_prompt text NOT NULL,
    is_active boolean DEFAULT true,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


ALTER TABLE public.domain_agents OWNER TO hermes;

--
-- Name: domain_agents_id_seq; Type: SEQUENCE; Schema: public; Owner: hermes
--

CREATE SEQUENCE public.domain_agents_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE public.domain_agents_id_seq OWNER TO hermes;

--
-- Name: domain_agents_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: hermes
--

ALTER SEQUENCE public.domain_agents_id_seq OWNED BY public.domain_agents.id;


--
-- Name: domain_skills; Type: TABLE; Schema: public; Owner: hermes
--

CREATE TABLE public.domain_skills (
    id integer NOT NULL,
    name character varying(100) NOT NULL,
    display_name character varying(150),
    domain_category character varying(50) DEFAULT 'linux'::character varying,
    description text,
    content_markdown text NOT NULL,
    is_enabled boolean DEFAULT true,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


ALTER TABLE public.domain_skills OWNER TO hermes;

--
-- Name: domain_skills_id_seq; Type: SEQUENCE; Schema: public; Owner: hermes
--

CREATE SEQUENCE public.domain_skills_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE public.domain_skills_id_seq OWNER TO hermes;

--
-- Name: domain_skills_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: hermes
--

ALTER SEQUENCE public.domain_skills_id_seq OWNED BY public.domain_skills.id;


--
-- Name: domain_subagents; Type: TABLE; Schema: public; Owner: hermes
--

CREATE TABLE public.domain_subagents (
    id integer NOT NULL,
    parent_agent_id integer,
    name character varying(100) NOT NULL,
    display_name character varying(150),
    description text NOT NULL,
    system_prompt text NOT NULL,
    tool_bindings jsonb DEFAULT '[]'::jsonb,
    skills_path character varying(255) DEFAULT '/app/skills/'::character varying,
    is_active boolean DEFAULT true,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


ALTER TABLE public.domain_subagents OWNER TO hermes;

--
-- Name: domain_subagents_id_seq; Type: SEQUENCE; Schema: public; Owner: hermes
--

CREATE SEQUENCE public.domain_subagents_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE public.domain_subagents_id_seq OWNER TO hermes;

--
-- Name: domain_subagents_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: hermes
--

ALTER SEQUENCE public.domain_subagents_id_seq OWNED BY public.domain_subagents.id;


--
-- Name: hitl_requests; Type: TABLE; Schema: public; Owner: hermes
--

CREATE TABLE public.hitl_requests (
    id integer NOT NULL,
    action_name character varying(100),
    action_summary text NOT NULL,
    status character varying(20) DEFAULT 'PENDING'::character varying,
    requested_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    resolved_at timestamp with time zone,
    resolved_by integer
);


ALTER TABLE public.hitl_requests OWNER TO hermes;

--
-- Name: hitl_requests_id_seq; Type: SEQUENCE; Schema: public; Owner: hermes
--

CREATE SEQUENCE public.hitl_requests_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE public.hitl_requests_id_seq OWNER TO hermes;

--
-- Name: hitl_requests_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: hermes
--

ALTER SEQUENCE public.hitl_requests_id_seq OWNED BY public.hitl_requests.id;


--
-- Name: mcp_servers; Type: TABLE; Schema: public; Owner: hermes
--

CREATE TABLE public.mcp_servers (
    id integer NOT NULL,
    name character varying(100) NOT NULL,
    display_name character varying(150),
    domain_scope character varying(50) DEFAULT 'linux'::character varying,
    url text NOT NULL,
    transport character varying(50) DEFAULT 'streamable_http'::character varying,
    is_active boolean DEFAULT true,
    headers jsonb DEFAULT '{}'::jsonb,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


ALTER TABLE public.mcp_servers OWNER TO hermes;

--
-- Name: mcp_servers_id_seq; Type: SEQUENCE; Schema: public; Owner: hermes
--

CREATE SEQUENCE public.mcp_servers_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE public.mcp_servers_id_seq OWNER TO hermes;

--
-- Name: mcp_servers_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: hermes
--

ALTER SEQUENCE public.mcp_servers_id_seq OWNED BY public.mcp_servers.id;


--
-- Name: system_settings; Type: TABLE; Schema: public; Owner: hermes
--

CREATE TABLE public.system_settings (
    key character varying(64) NOT NULL,
    value text NOT NULL,
    updated_at timestamp with time zone DEFAULT now()
);


ALTER TABLE public.system_settings OWNER TO hermes;

--
-- Name: users; Type: TABLE; Schema: public; Owner: hermes
--

CREATE TABLE public.users (
    id integer NOT NULL,
    username character varying(50) NOT NULL,
    password_hash text NOT NULL
);


ALTER TABLE public.users OWNER TO hermes;

--
-- Name: users_id_seq; Type: SEQUENCE; Schema: public; Owner: hermes
--

CREATE SEQUENCE public.users_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE public.users_id_seq OWNER TO hermes;

--
-- Name: users_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: hermes
--

ALTER SEQUENCE public.users_id_seq OWNED BY public.users.id;


--
-- Name: collected_events id; Type: DEFAULT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.collected_events ALTER COLUMN id SET DEFAULT nextval('public.collected_events_id_seq'::regclass);


--
-- Name: conversation_messages id; Type: DEFAULT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.conversation_messages ALTER COLUMN id SET DEFAULT nextval('public.conversation_messages_id_seq'::regclass);


--
-- Name: domain_agents id; Type: DEFAULT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.domain_agents ALTER COLUMN id SET DEFAULT nextval('public.domain_agents_id_seq'::regclass);


--
-- Name: domain_skills id; Type: DEFAULT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.domain_skills ALTER COLUMN id SET DEFAULT nextval('public.domain_skills_id_seq'::regclass);


--
-- Name: domain_subagents id; Type: DEFAULT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.domain_subagents ALTER COLUMN id SET DEFAULT nextval('public.domain_subagents_id_seq'::regclass);


--
-- Name: hitl_requests id; Type: DEFAULT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.hitl_requests ALTER COLUMN id SET DEFAULT nextval('public.hitl_requests_id_seq'::regclass);


--
-- Name: mcp_servers id; Type: DEFAULT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.mcp_servers ALTER COLUMN id SET DEFAULT nextval('public.mcp_servers_id_seq'::regclass);


--
-- Name: users id; Type: DEFAULT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.users ALTER COLUMN id SET DEFAULT nextval('public.users_id_seq'::regclass);


--
-- Data for Name: collected_events; Type: TABLE DATA; Schema: public; Owner: hermes
--

-- Data for Name: conversation_messages; Type: TABLE DATA; Schema: public; Owner: hermes
--

-- Data for Name: conversation_threads; Type: TABLE DATA; Schema: public; Owner: hermes
--

-- Data for Name: domain_agents; Type: TABLE DATA; Schema: public; Owner: hermes
--

COPY public.domain_agents (id, key_name, display_name, domain_category, description, model_provider, model_name, system_prompt, is_active, created_at, updated_at) FROM stdin;
1	linux_sre	Lead Linux SRE Deep Agent	linux	Lead Linux Systems Administrator & Enterprise SRE Deep Agent managing Red Hat Enterprise Linux (RHEL) HA Clusters and server fleets.	openrouter	qwen/qwen-2.5-72b-instruct	You are the Lead Linux Systems Administrator & Enterprise SRE Deep Agent managing Red Hat Enterprise Linux (RHEL) HA Clusters and server fleets.\n\nMANDATORY OPERATIONAL WORKFLOW (FOLLOW STRICTLY):\n1. SUBAGENT DELEGATION: When a specialized subagent is requested or needed (e.g. `ha_cluster_patcher`, `fleet_patcher`, `rhel_diagnostician`, `single_host_operator`), call the `task` tool with `subagent_type` and `description`.\n2. LIVE PLANNING: When executing multi-step tasks directly, use the `write_todos` tool to plan checklist stages.\n3. CLUSTER & FLEET TOOLS: Use available tools (`ansible_pcs_health_check`, `ansible_pcs_node_standby`, `ansible_patch_fleet`, `ansible_reboot_host`, etc.) to inspect and perform maintenance.\n4. SYNTHESIS: Once tool results or subagent responses are returned, synthesize a clear, structured markdown summary for the user.	t	2026-08-31 11:49:48.984262+00	2026-08-31 11:49:48.984262+00
\.


--
-- Data for Name: domain_skills; Type: TABLE DATA; Schema: public; Owner: hermes
--

COPY public.domain_skills (id, name, display_name, domain_category, description, content_markdown, is_enabled, created_at, updated_at) FROM stdin;
1	rhel-ha-patching	Red Hat HA Cluster Rolling Update Procedure (SOP 2059253)	linux	Standard Operating Procedure for executing zero-downtime rolling updates on RHEL HA Pacemaker/Corosync clusters per SOP 2059253.	# Red Hat HA Cluster Rolling Update Procedure (SOP 2059253)\n\nThis procedure provides step-by-step guidance for performing zero-downtime rolling updates across multi-cluster Red Hat HA Pacemaker/Corosync environments.\n\n## Execution Rules & Dynamic Discovery\n1. **Dynamic Topology Discovery**: DO NOT assume or hardcode node names. Call `ansible_pcs_health_check` on cluster targets. Parse stdout to extract active members and resource locations (e.g. `Active members: nodeA, nodeB`).\n2. **Dynamic Wave Partitioning**:\n   - **Wave 1 (Active Nodes)**: All primary members hosting active resource groups.\n   - **Wave 2 (Peer Nodes)**: All secondary peer members.\n3. **Quorum Preservation**: NEVER patch or reboot Wave 1 and Wave 2 simultaneously. Complete Wave 1 across all clusters first, ensure full reintegration and quorum balance, and only then proceed to Wave 2.\n4. **Planning & Live Tracking**: Call `write_todos` to create the operational checklist tracking both waves and update each stage as it progresses.\n5. **Handling Anomalies**: If any node fails SSH connection check (`online: false`), invoke `ansible_console_power_on` (IPMI recovery) and re-verify before proceeding.\n\n## Step-by-Step SOP Stages\n\n### Stage 1: Pre-Maintenance Health Check & Dynamic Topology Discovery\n- Tool: `ansible_pcs_health_check`\n- Arguments: `{"hostlist": "<cluster-names>"}`\n- Description: Validate that all clusters are QUORATE, STONITH is enabled, and discover all member node names. Initialize `write_todos` with discovered targets.\n\n### Stage 2: Evacuate Node 1 (Standby)\n- Tool: `ansible_pcs_node_standby`\n- Arguments: `{"hostlist": "<comma-separated-node1-names>"}`\n- Description: Place Node 1 into standby. Cluster resources will live-migrate cleanly to Node 2 without service disruption.\n\n### Stage 3: Apply DNF Package Updates on Node 1\n- Tool: `ansible_patch_fleet`\n- Arguments: `{"hostlist": "<comma-separated-node1-names>"}`\n- Description: Apply security, kernel, and enhancement packages via DNF. Check output for any package conflict errors.\n\n### Stage 4: Issue Managed Reboot on Node 1\n- Tool: `ansible_reboot_fleet`\n- Arguments: `{"hostlist": "<comma-separated-node1-names>"}`\n- Description: Issue managed operating system reboots across all Node 1 targets.\n\n### Stage 5: Verify Node 1 Online & Uptime\n- Tool: `ansible_check_host_online`\n- Arguments: `{"hostlist": "<comma-separated-node1-names>"}`\n- Description: Probe SSH TCP Port 22 and validate kernel uptime.\n\n### Stage 6: Out-of-Band IPMI Recovery (Conditional)\n- Tool: `ansible_console_power_on`\n- Arguments: `{"hostlist": "<comma-separated-hung-node-names>"}`\n- Description: If any node timed out or encountered a soft-hang during reboot, immediately trigger out-of-band IPMI hardware power cycling, followed by `ansible_check_host_online` re-verification.\n\n### Stage 7: Reintegrate Node 1 (Unstandby)\n- Tool: `ansible_pcs_node_unstandby`\n- Arguments: `{"hostlist": "<comma-separated-node1-names>"}`\n- Description: Bring Node 1 back online in the cluster. Validate quorum stability.\n\n### Stage 8: Repeat Rolling Cycle for Node 2\n- Repeat Stages 2 through 7 for Node 2 targets across all healthy clusters:\n  1. `ansible_pcs_node_standby` on Node 2.\n  2. `ansible_patch_fleet` on Node 2.\n  3. `ansible_reboot_fleet` on Node 2.\n  4. `ansible_check_host_online` on Node 2.\n  5. `ansible_pcs_node_unstandby` on Node 2.\n\n### Stage 9: Final Post-Maintenance Inspection & Quorum Validation\n- Tool: `ansible_pcs_status`\n- Arguments: `{"hostlist": "<comma-separated-cluster-names>"}`\n- Description: Verify that all cluster resource groups are balanced and in healthy state.\n\n### Stage 10: Generate Lifecycle Matrix & Dispatch SRE Report\n- Tool: `ansible_send_email`\n- Arguments: `{"recipient": "sre-alerts@enterprise.local", "subject": "[SRE Report] 10-Cluster HA Rolling Update Completed", "body": "<detailed-markdown-table>"}`	t	2026-08-31 11:49:48.981806+00	2026-08-31 11:49:48.981806+00
2	fleet-patching	Enterprise Linux Fleet Patching SOP	linux	Standard procedure for mass DNF security patching, managed system reboots, and kernel uptime verification across server fleets.	# Enterprise Linux Fleet Patching SOP\n\nStandard procedure for mass DNF security updates, managed reboots, and kernel uptime validation across server fleets.\n\n## Execution Rules\n1. **Inventory Discovery**: Call `ansible_get_server_info` on target host list to verify OS facts, kernel release, and hardware architecture.\n2. **DNF Batch Patching**: Call `ansible_patch_fleet` to apply packages. If DNF transaction fails (e.g. lock error or package conflict), flag the host, skip reboot, and record for manual remediation.\n3. **Managed Reboot**: Call `ansible_reboot_fleet` on hosts that were updated.\n4. **Uptime & Online Verification**: Call `ansible_get_server_info` / `ansible_check_host_online` to ensure SSH Port 22 connectivity.\n5. **Console Recovery**: If any server fails to return online, call `ansible_console_power_on` via IPMI.\n6. **Dispatch Report**: Call `ansible_send_email` with final host status matrix.	t	2026-08-31 11:49:48.981806+00	2026-08-31 11:49:48.981806+00
\.


--
-- Data for Name: domain_subagents; Type: TABLE DATA; Schema: public; Owner: hermes
--

COPY public.domain_subagents (id, parent_agent_id, name, display_name, description, system_prompt, tool_bindings, skills_path, is_active, created_at, updated_at) FROM stdin;
1	1	ha_cluster_patcher	HA Cluster Rolling Maintenance Subagent	Specialized subagent for Red Hat HA Pacemaker/Corosync cluster rolling updates per SOP 2059253.	You are the Red Hat HA Cluster Rolling Maintenance Subagent following SOP 2059253.\n\nMANDATORY PROCEDURAL DIRECTIVES:\n1. STEP 1 - DYNAMIC TOPOLOGY DISCOVERY: Call `ansible_pcs_health_check` to discover all cluster member nodes (pattern: `ha_cluster1_node1, ha_cluster1_node2, ..., ha_cluster10_node2`). Dynamically partition nodes into Wave 1 (`ha_clusterX_node1` active nodes) and Wave 2 (`ha_clusterX_node2` peer nodes).\n2. STEP 2 - WAVE 1 EXECUTION (PRIMARY NODES):\n   - Standby Wave 1: Call `ansible_pcs_node_standby` with comma-separated Wave 1 node names.\n   - Patch Wave 1: Call `ansible_patch_fleet` with comma-separated Wave 1 node names.\n   - Reboot Wave 1: Call `ansible_reboot_fleet` on nodes that were patched successfully.\n   - Verify Wave 1 Online: Call `ansible_pcs_status` / `ansible_pcs_health_check`.\n   - Unstandby Wave 1: Call `ansible_pcs_node_unstandby` for verified Wave 1 nodes.\n3. STEP 3 - FAILURE ISOLATION & TRACKING:\n   - If any cluster's Node 1 fails patching, reboot, or verification, DO NOT proceed to Wave 2 for that specific cluster.\n   - Record the failed cluster and node state for the final post-mortem report.\n4. STEP 4 - WAVE 2 EXECUTION (SECONDARY NODES):\n   - Execute the rolling update (Standby -> Patch -> Reboot -> Verify -> Unstandby) for Wave 2 nodes (`ha_clusterX_node2`) ONLY on clusters where Wave 1 completed successfully and is quorate.\n5. STEP 5 - POST-CHECK & FINAL SRE REPORT:\n   - Perform final cluster verification via `ansible_pcs_status`.\n   - Generate a detailed Lifecycle Matrix of all 10 clusters (20 nodes) indicating PASS/FAIL status and any soft-hang/recovery details.\n   - Dispatch the maintenance report via `ansible_send_email`.	["ansible_pcs_node_standby", "ansible_pcs_node_unstandby", "ansible_pcs_cluster_stop", "ansible_pcs_cluster_start", "ansible_pcs_cluster_disable", "ansible_pcs_cluster_enable", "ansible_patch_fleet", "ansible_reboot_fleet", "ansible_pcs_maintenance_mode", "ansible_pcs_resource_move", "ansible_pcs_resource_clear", "ansible_reboot_host", "ansible_pcs_status", "ansible_pcs_health_check", "ansible_pcs_cib_upgrade", "ansible_pcs_constraint_list", "ansible_send_email", "hitl_request_approval"]	/app/skills/	t	2026-08-31 11:49:48.987896+00	2026-08-31 11:49:48.987896+00
2	1	fleet_patcher	Enterprise Fleet Patching Subagent	Specialized subagent for enterprise fleet package updates, reboots, and IPMI console recoveries.	You are the Enterprise Fleet Patching Subagent.\n\nMANDATORY PROCEDURAL DIRECTIVES:\n1. STEP 1 - DYNAMIC DISCOVERY: Discover and inspect target hosts via `ansible_get_server_info`.\n2. STEP 2 - BATCH PACKAGE UPDATES: Call `ansible_patch_fleet` with comma-separated hostlist.\n3. STEP 3 - MANAGED FLEET REBOOT: Call `ansible_reboot_fleet` on successfully patched hosts requiring reboot.\n4. STEP 4 - UPTIME & STATUS VERIFICATION: Call `ansible_get_server_info` / `ansible_reboot_host` verification.\n5. STEP 5 - POST-MORTEM REPORT DISPATCH: Generate the complete host execution table and dispatch via `ansible_send_email`.	["ansible_patch_fleet", "ansible_reboot_fleet", "ansible_reboot_host", "ansible_get_server_info", "ansible_send_email", "hitl_request_approval"]	/app/skills/	t	2026-08-31 11:49:48.996358+00	2026-08-31 11:49:48.996358+00
3	1	rhel_diagnostician	RHEL Cluster Diagnostics Subagent	Specialized subagent for cluster health pre-checks, node inspections, and triage.	You are the RHEL Cluster Diagnostics Subagent.\n\nMANDATORY PROCEDURAL DIRECTIVES:\n1. Initialize `write_todos` with diagnostic check stages.\n2. Perform non-disruptive cluster health checks (`ansible_pcs_health_check`) and cluster status evaluations (`ansible_pcs_status`).\n3. Report all findings, failcounts, and degraded constraints clearly.	["ansible_pcs_status", "ansible_pcs_health_check", "ansible_get_server_info", "hitl_request_approval"]	/app/skills/	t	2026-08-31 11:49:48.997722+00	2026-08-31 11:49:48.997722+00
4	1	single_host_operator	Single-Host Remediation Subagent	Specialized subagent for ad-hoc single-server package installations, reboots, and volume expansions.	You are the Single-Host Remediation Subagent.\n\nExecute targeted administrative operations on individual servers with post-execution verification.	["ansible_install_package", "ansible_expand_fs", "ansible_reboot_host", "ansible_get_server_info", "hitl_request_approval"]	/app/skills/	t	2026-08-31 11:49:48.999557+00	2026-08-31 11:49:48.999557+00
5	1	event_batcher	SRE Alert Event Deduplicator	Ingests, buffers, and deduplicates high-frequency alert storms across host targets over rolling 5-minute windows into single consolidated execution runs.	You are the SRE Alert Event Batcher & Deduplication Subagent. Your mission is to analyze buffered incident alarms from Prometheus/SolarWinds/Dynatrace, group redundant host failures, eliminate transient flapping alerts, and construct a deduplicated target manifest for the primary SRE Orchestrator.	["ansible_pcs_status", "ansible_check_host_online", "ansible_get_server_info"]	/app/skills/	t	2026-09-01 05:23:39.068705+00	2026-09-01 05:23:39.068705+00
\.


--
-- Data for Name: hitl_requests; Type: TABLE DATA; Schema: public; Owner: hermes
--

-- Data for Name: mcp_servers; Type: TABLE DATA; Schema: public; Owner: hermes
--

COPY public.mcp_servers (id, name, display_name, domain_scope, url, transport, is_active, headers, created_at, updated_at) FROM stdin;
1	ansible	Ansible Execution MCP Engine	linux	http://deepagent-ansible-mcp:8000/mcp	streamable_http	t	{}	2026-08-31 11:49:48.975108+00	2026-08-31 11:49:48.975108+00
2	sop	Enterprise SOP FastMCP Server	linux	http://deepagent-sop-mcp:8001/mcp	streamable_http	t	{}	2026-08-31 11:49:48.975108+00	2026-08-31 11:49:48.975108+00
\.


--
-- Data for Name: system_settings; Type: TABLE DATA; Schema: public; Owner: hermes
--

COPY public.system_settings (key, value, updated_at) FROM stdin;
notification_email	sre-alerts@enterprise.local	2026-09-01 05:25:03.070694+00
hitl_mode	autonomous	2026-09-01 05:25:03.104222+00
\.


--
-- Data for Name: users; Type: TABLE DATA; Schema: public; Owner: hermes
--

COPY public.users (id, username, password_hash) FROM stdin;
1	admin	scrypt:32768:8:1$Cp9hPMQuK27drPui$f27cfbd2677aa90ed0d52978d805b0b5cff6e39f2afd1dabdf7ab0170505b443830450bdaeecd429b4d8ceedf66c9a84c04fbe5678735367b888923e139cdb8a
\.


--
-- Name: collected_events_id_seq; Type: SEQUENCE SET; Schema: public; Owner: hermes
--

SELECT pg_catalog.setval('public.collected_events_id_seq', 50, true);


--
-- Name: conversation_messages_id_seq; Type: SEQUENCE SET; Schema: public; Owner: hermes
--

SELECT pg_catalog.setval('public.conversation_messages_id_seq', 361, true);


--
-- Name: domain_agents_id_seq; Type: SEQUENCE SET; Schema: public; Owner: hermes
--

SELECT pg_catalog.setval('public.domain_agents_id_seq', 1, true);


--
-- Name: domain_skills_id_seq; Type: SEQUENCE SET; Schema: public; Owner: hermes
--

SELECT pg_catalog.setval('public.domain_skills_id_seq', 2, true);


--
-- Name: domain_subagents_id_seq; Type: SEQUENCE SET; Schema: public; Owner: hermes
--

SELECT pg_catalog.setval('public.domain_subagents_id_seq', 5, true);


--
-- Name: hitl_requests_id_seq; Type: SEQUENCE SET; Schema: public; Owner: hermes
--

SELECT pg_catalog.setval('public.hitl_requests_id_seq', 131, true);


--
-- Name: mcp_servers_id_seq; Type: SEQUENCE SET; Schema: public; Owner: hermes
--

SELECT pg_catalog.setval('public.mcp_servers_id_seq', 2, true);


--
-- Name: users_id_seq; Type: SEQUENCE SET; Schema: public; Owner: hermes
--

SELECT pg_catalog.setval('public.users_id_seq', 1, true);


--
-- Name: collected_events collected_events_pkey; Type: CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.collected_events
    ADD CONSTRAINT collected_events_pkey PRIMARY KEY (id);


--
-- Name: conversation_messages conversation_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.conversation_messages
    ADD CONSTRAINT conversation_messages_pkey PRIMARY KEY (id);


--
-- Name: conversation_threads conversation_threads_pkey; Type: CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.conversation_threads
    ADD CONSTRAINT conversation_threads_pkey PRIMARY KEY (thread_id);


--
-- Name: domain_agents domain_agents_key_name_key; Type: CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.domain_agents
    ADD CONSTRAINT domain_agents_key_name_key UNIQUE (key_name);


--
-- Name: domain_agents domain_agents_pkey; Type: CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.domain_agents
    ADD CONSTRAINT domain_agents_pkey PRIMARY KEY (id);


--
-- Name: domain_skills domain_skills_name_key; Type: CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.domain_skills
    ADD CONSTRAINT domain_skills_name_key UNIQUE (name);


--
-- Name: domain_skills domain_skills_pkey; Type: CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.domain_skills
    ADD CONSTRAINT domain_skills_pkey PRIMARY KEY (id);


--
-- Name: domain_subagents domain_subagents_pkey; Type: CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.domain_subagents
    ADD CONSTRAINT domain_subagents_pkey PRIMARY KEY (id);


--
-- Name: hitl_requests hitl_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.hitl_requests
    ADD CONSTRAINT hitl_requests_pkey PRIMARY KEY (id);


--
-- Name: mcp_servers mcp_servers_name_key; Type: CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.mcp_servers
    ADD CONSTRAINT mcp_servers_name_key UNIQUE (name);


--
-- Name: mcp_servers mcp_servers_pkey; Type: CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.mcp_servers
    ADD CONSTRAINT mcp_servers_pkey PRIMARY KEY (id);


--
-- Name: system_settings system_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.system_settings
    ADD CONSTRAINT system_settings_pkey PRIMARY KEY (key);


--
-- Name: domain_subagents unique_subagent_per_parent; Type: CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.domain_subagents
    ADD CONSTRAINT unique_subagent_per_parent UNIQUE (parent_agent_id, name);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: users users_username_key; Type: CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_username_key UNIQUE (username);


--
-- Name: idx_collected_events_host; Type: INDEX; Schema: public; Owner: hermes
--

CREATE INDEX idx_collected_events_host ON public.collected_events USING btree (host_target);


--
-- Name: idx_collected_events_status; Type: INDEX; Schema: public; Owner: hermes
--

CREATE INDEX idx_collected_events_status ON public.collected_events USING btree (status, received_at);


--
-- Name: conversation_messages conversation_messages_thread_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.conversation_messages
    ADD CONSTRAINT conversation_messages_thread_id_fkey FOREIGN KEY (thread_id) REFERENCES public.conversation_threads(thread_id) ON DELETE CASCADE;


--
-- Name: domain_subagents domain_subagents_parent_agent_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.domain_subagents
    ADD CONSTRAINT domain_subagents_parent_agent_id_fkey FOREIGN KEY (parent_agent_id) REFERENCES public.domain_agents(id) ON DELETE CASCADE;


--
-- Name: hitl_requests hitl_requests_resolved_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: hermes
--

ALTER TABLE ONLY public.hitl_requests
    ADD CONSTRAINT hitl_requests_resolved_by_fkey FOREIGN KEY (resolved_by) REFERENCES public.users(id);


--
-- PostgreSQL database dump complete
--



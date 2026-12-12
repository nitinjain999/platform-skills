import type {ReactNode} from 'react';
import Link from '@docusaurus/Link';
import useDocusaurusContext from '@docusaurus/useDocusaurusContext';
import Layout from '@theme/Layout';
import Tabs from '@theme/Tabs';
import TabItem from '@theme/TabItem';
import CodeBlock from '@theme/CodeBlock';

// Plain requests shown on the first screen. Each one is a trigger from the
// "Use when" part of that skill's description in skills/<name>/SKILL.md, so
// change the wording there first, then here.
const HERO_REQUESTS = [
  {say: 'Address the review comments on my PR', skill: 'triage', link: '/commands/triage'},
  {say: 'My pod is in CrashLoopBackOff', skill: 'kubernetes', link: '/commands/kubernetes'},
  {say: 'Review this Dockerfile', skill: 'dockerfile', link: '/commands/dockerfile'},
  {say: 'Is this ready for production?', skill: 'preflight', link: '/commands/preflight'},
];

function Hero() {
  // Read from customFields, which docusaurus.config.js derives from
  // .claude-plugin/plugin.json. Do not hardcode a version here: the previous
  // hardcoded string sat at v1.38.0 across three releases because no gate
  // covered website/.
  const {siteConfig} = useDocusaurusContext();
  const version = siteConfig.customFields?.pluginVersion as string;
  return (
    <div className="hero-section">
      <div className="hero-section__eyebrow">
        v{version} ·{' '}
        <a href="https://github.com/nitinjain999/platform-skills/blob/main/CHANGELOG.md">
          What&apos;s new
        </a>
      </div>
      <h1 className="hero-section__title">Platform Skills</h1>
      <p className="hero-section__subtitle">
        Tell Claude Code or GitHub Copilot what you need, in plain language. The matching
        skill loads by itself and answers with blast radius, validation and rollback.
      </p>
      <div className="hero-requests">
        <div className="hero-requests__label">You say</div>
        {HERO_REQUESTS.map((r) => (
          <div className="hero-request" key={r.skill}>
            <span className="hero-request__say">&ldquo;{r.say}&rdquo;</span>
            <span className="hero-request__skill">
              loads <Link to={r.link}>{r.skill}</Link>
            </span>
          </div>
        ))}
        <div className="hero-requests__note">
          Typing the command, <code>/platform-skills:&lt;name&gt;</code>, still works.
        </div>
      </div>
      <div className="hero-section__ctas">
        <Link className="button button--primary button--lg" to="/using-the-handbook">
          Using the handbook
        </Link>
        <Link
          className="button button--secondary button--lg"
          to="https://github.com/nitinjain999/platform-skills"
        >
          View on GitHub
        </Link>
      </div>
      <div className="hero-section__badge">
        Works with Claude Code · Cursor · VS Code / Copilot · Codex
      </div>
    </div>
  );
}

// What a developer does with the handbook, in the order they do it. Every
// statement here is in README.md or INSTALLATION.md; change it there first.
const USAGE_STEPS = [
  {
    step: '1',
    title: 'Say what you need',
    desc: 'Describe the task in your own words. The skill whose description matches loads by itself, in Claude Code and in GitHub Copilot. Typing the command still works.',
  },
  {
    step: '2',
    title: 'Run start in a repository',
    desc: '/platform-skills:start reads the tracked files and proposes the three to five commands worth running first. It calls no cluster or cloud account and changes nothing.',
  },
  {
    step: '3',
    title: 'Read the answer',
    desc: 'A skill answers with the diagnosis, the fix and its blast radius, the commands that validate it and the way to roll it back.',
  },
  {
    step: '4',
    title: 'Say yes before anything changes',
    desc: 'Every skill asks before it commits, pushes, posts to a pull request or changes a cluster or cloud account.',
  },
  {
    step: '5',
    title: 'Report a wrong step',
    desc: 'When a step turns out wrong or out of date, the skill says so and offers to file a GitHub issue for the handbook, with your project’s details left out, only if you agree.',
  },
];

function UsageSteps() {
  return (
    <section className="feature-strip">
      <h2 className="feature-strip__heading">How you use it</h2>
      <div className="feature-grid feature-grid--steps">
        {USAGE_STEPS.map((s) => (
          <div className="feature-tile" key={s.step}>
            <div className="feature-tile__icon feature-tile__icon--step">{s.step}</div>
            <div className="feature-tile__title">{s.title}</div>
            <div className="feature-tile__desc">{s.desc}</div>
          </div>
        ))}
      </div>
      <p className="usage-steps__more">
        <Link to="/using-the-handbook">Using the handbook</Link> covers each step with examples.
      </p>
    </section>
  );
}

function ProblemStatement() {
  return (
    <section className="problem-section">
      <div className="problem-section__inner">
        <div className="problem-section__label">The problem</div>
        <h2 className="problem-section__heading">
          AI agents are great at writing YAML.<br />They&apos;re not great at knowing what happens next.
        </h2>
        <div className="problem-grid">
          <div className="problem-item">
            <div className="problem-item__icon">💥</div>
            <div className="problem-item__text">Adds a CPU limit that throttles production at peak load</div>
          </div>
          <div className="problem-item">
            <div className="problem-item__icon">🔓</div>
            <div className="problem-item__text">Writes IAM policies with wildcards because it&apos;s &quot;simpler&quot;</div>
          </div>
          <div className="problem-item">
            <div className="problem-item__icon">🕳️</div>
            <div className="problem-item__text">No mention of what breaks if the change is wrong</div>
          </div>
          <div className="problem-item">
            <div className="problem-item__icon">🤷</div>
            <div className="problem-item__text">No validation steps. No rollback plan. Ships anyway.</div>
          </div>
        </div>
        <p className="problem-section__resolution">
          Platform Skills is a plugin that teaches your agent to think like a senior platform engineer —
          not just generate, but reason.
        </p>
      </div>
    </section>
  );
}

const STAR_SCENARIOS = [
  {
    tag: 'Security',
    situation: 'A pipeline flags a CRITICAL CVE in your base image 30 minutes before a release window.',
    task: 'Scan the image, understand blast radius, decide whether to block or accept risk with a documented exception.',
    command: '/platform-skills:trivy image',
    result: 'Severity-gated scan with exploitability context, a pre-filled .trivyignore entry with expiry date, and a go/no-go recommendation with rollback path if you ship.',
  },
  {
    tag: 'Code Review',
    situation: 'Copilot left 12 unresolved review threads on your PR. Release is blocked until they\'re cleared.',
    task: 'Classify each comment, fix the real issues, reply to every thread, and resolve them — without missing one.',
    command: '/platform-skills:triage --all 100',
    result: 'Every thread triaged: ACTIONABLE ones fixed, INFORMATIONAL ones answered, NOT_APPLICABLE ones closed with a reason. It asks before it commits, pushes or replies. Summary table printed.',
  },
  {
    tag: 'CI/CD',
    situation: 'Your workflows have never been audited. Someone asks whether a PR from a fork could steal your deploy credentials.',
    task: 'Audit every workflow and composite action, separate real exposure from noise, and decide what to pin and what to fix first.',
    command: '/platform-skills:zizmor',
    result: 'Findings grouped by severity with the four online-only audits named explicitly, an explicit hash-pin vs semver-tag decision (SHA recommended, and why), auto-fixable items applied as a reviewable diff, and a CI gate that starts advisory instead of blocking every PR on day one.',
  },
  {
    tag: 'Infrastructure',
    situation: 'Security asks if a Terraform change is safe to apply to production. You have 20 minutes.',
    task: 'Scan against the actual plan (not just source), surface HIGH/CRITICAL findings, map them to SOC 2 controls.',
    command: '/platform-skills:checkov plan',
    result: 'Deep analysis against live state values, findings grouped by control, a .checkov.baseline diff showing what\'s new vs existing, and a one-line verdict: safe / needs fix / block.',
  },
];

function StarScenarios() {
  return (
    <section className="star-section">
      <div className="star-section__label">Real usage, real results</div>
      <h2 className="star-section__heading">See it in a real situation</h2>
      <p className="star-section__sub">
        Every command follows the same pattern: understand the situation, take the right action, show the result.
      </p>
      <div className="star-cards">
        {STAR_SCENARIOS.map((s) => (
          <div className="star-card" key={s.command}>
            <div className="star-card__tag">{s.tag}</div>
            <div className="star-card__row">
              <span className="star-card__letter">S</span>
              <span className="star-card__content">{s.situation}</span>
            </div>
            <div className="star-card__row">
              <span className="star-card__letter">T</span>
              <span className="star-card__content">{s.task}</span>
            </div>
            <div className="star-card__row star-card__row--action">
              <span className="star-card__letter star-card__letter--action">A</span>
              <code className="star-card__command">{s.command}</code>
            </div>
            <div className="star-card__row">
              <span className="star-card__letter star-card__letter--result">R</span>
              <span className="star-card__content">{s.result}</span>
            </div>
          </div>
        ))}
      </div>
    </section>
  );
}

const FEATURES = [
  {
    icon: '⎈',
    title: 'Kubernetes',
    desc: 'Cluster baseline, Helm, KEDA autoscaling, Karpenter node provisioning',
  },
  {
    icon: '🔄',
    title: 'GitOps',
    desc: 'Flux CD, Argo CD, OCI delivery, Flux Operator, gitless clusters',
  },
  {
    icon: '🏗️',
    title: 'Terraform',
    desc: 'Blast radius analysis, IAM least-privilege, SOC 2 controls',
  },
  {
    icon: '☁️',
    title: 'AWS & Azure',
    desc: 'CloudFront, WAF, Lambda@Edge, IAM / IRSA, AKS, Workload Identity, Azure Policy',
  },
  {
    icon: '⚙️',
    title: 'GitHub Actions',
    desc: 'OIDC federation, SHA pinning, token scoping, composite actions, zizmor workflow audit',
  },
  {
    icon: '🔐',
    title: 'Secrets',
    desc: 'External Secrets Operator, Sealed Secrets, provider setup, rotation runbook, audit',
  },
  {
    icon: '🔒',
    title: 'Security',
    desc: 'Supply chain (Cosign, SBOM, SLSA), Falco, OPA, Kyverno, Trivy',
  },
  {
    icon: '📊',
    title: 'Observability',
    desc: 'Datadog, Dynatrace, OpenTelemetry, LLM observability, DORA',
  },
];

const GOVERNANCE_CAPABILITIES = [
  {
    name: '/platform-skills:ai-governance',
    desc: 'Decides what an AI agent is allowed to do in your repo. Real-time session hooks for Copilot and Claude Code deny edits to protected paths and dangerous shell commands before they run. A merge-time check then re-runs the base branch\u2019s copy of the policy against the pull request\u2019s diff, so a PR cannot weaken the rule meant to catch it. Its scope is bounded and documented: it is a pull_request check, so a direct push to a branch it does not run on is not covered, and edits to the workflow file itself need CODEOWNERS review rather than the check. Three enforcement tiers so a rollout starts by logging, not blocking.',
    link: '/platform-skills/commands/ai-governance',
  },
  {
    name: '/platform-skills:token-optimizer',
    desc: 'Decides which model does the reading. Broad repository discovery moves to a cheaper worker through each client’s native subagent, while the main agent keeps decisions and targeted verification. Ships a runnable benchmark rather than a savings claim, and reports delegation, worker model, redirection and read limit as four separate states, splitting the requested model from the observed one so nothing reads as proven when it is not.',
    link: '/platform-skills/commands/token-optimizer',
  },
];

function GovernanceSection() {
  return (
    <section className="feature-strip">
      <h2 className="feature-strip__heading">
        Govern what your agent does, and what it costs
      </h2>
      <p className="install-section__sub">
        Two companion commands. One bounds an agent&apos;s authority, the other bounds its
        spend. They register on the same hook event and their failure directions are
        deliberately opposite: the governance evaluator fails closed once it runs, so a
        broken policy denies rather than waving work through, while the cost optimizer
        fails open so a broken config never blocks work. Neither can act if the
        client&apos;s hook transport times out or crashes &mdash; that always fails open,
        which is the gap the merge-time check exists to cover.
      </p>
      <div className="command-cards">
        {GOVERNANCE_CAPABILITIES.map((c) => (
          <div className="command-card" key={c.name}>
            <div className="command-card__name">
              <Link to={c.link}>{c.name}</Link>
            </div>
            <div className="command-card__desc">{c.desc}</div>
          </div>
        ))}
      </div>
    </section>
  );
}

function FeatureStrip() {
  const {siteConfig} = useDocusaurusContext();
  const commandCount = siteConfig.customFields?.commandCount as number;
  return (
    <section className="feature-strip">
      <h2 className="feature-strip__heading">{commandCount} commands. Every domain a platform team touches.</h2>
      <div className="feature-grid">
        {FEATURES.map((f) => (
          <div className="feature-tile" key={f.title}>
            <div className="feature-tile__icon">{f.icon}</div>
            <div className="feature-tile__title">{f.title}</div>
            <div className="feature-tile__desc">{f.desc}</div>
          </div>
        ))}
      </div>
    </section>
  );
}

// Every command below is copied from INSTALLATION.md, the verified install
// page. Change it there first, then here.
const CLONE_COMMANDS = `git clone https://github.com/nitinjain999/platform-skills.git
cd platform-skills`;

function InstallSection() {
  return (
    <section className="install-section">
      <h2 className="install-section__heading">Install in your agent</h2>
      <p className="install-section__sub">
        Claude Code installs a plugin. GitHub Copilot, Cursor and Codex install from a clone.{' '}
        <a href="https://github.com/nitinjain999/platform-skills/blob/main/INSTALLATION.md">
          INSTALLATION.md
        </a>{' '}
        has the full steps.
      </p>
      <Tabs>
        <TabItem value="claude" label="Claude Code" default>
          <div className="install-block__step-label">Add the marketplace</div>
          <CodeBlock language="bash">
            claude plugin marketplace add nitinjain999/platform-skills
          </CodeBlock>
          <div className="install-block__step-label">Install</div>
          <CodeBlock language="bash">
            claude plugin install platform-skills@platform-skills
          </CodeBlock>
          <div className="install-block__step-label">Update</div>
          <CodeBlock language="bash">
            {`claude plugin marketplace update platform-skills
claude plugin update platform-skills@platform-skills`}
          </CodeBlock>
        </TabItem>
        <TabItem value="copilot" label="GitHub Copilot">
          <div className="install-block__step-label">Clone</div>
          <CodeBlock language="bash">{CLONE_COMMANDS}</CodeBlock>
          <div className="install-block__step-label">Install into your project</div>
          <CodeBlock language="bash">
            ./install.sh --skills --copilot --target /path/to/your-project
          </CodeBlock>
          <p>
            One install covers VS Code, Copilot CLI and the cloud agent. Commit{' '}
            <code>.agents/skills</code> and <code>.github/copilot-instructions.md</code> so your
            team and the cloud agent get them.
          </p>
          <div className="install-block__step-label">Update</div>
          <p>
            Pull the clone, run the same <code>install.sh</code> command again and commit.
          </p>
        </TabItem>
        <TabItem value="cursor" label="Cursor">
          <div className="install-block__step-label">Clone</div>
          <CodeBlock language="bash">{CLONE_COMMANDS}</CodeBlock>
          <div className="install-block__step-label">Install into your project</div>
          <CodeBlock language="bash">
            ./install.sh --skills --cursor --target /path/to/your-project
          </CodeBlock>
        </TabItem>
        <TabItem value="codex" label="Codex">
          <div className="install-block__step-label">Clone</div>
          <CodeBlock language="bash">{CLONE_COMMANDS}</CodeBlock>
          <div className="install-block__step-label">Install into your project</div>
          <CodeBlock language="bash">
            ./install.sh --skills --target /path/to/your-project
          </CodeBlock>
        </TabItem>
      </Tabs>
      <p className="install-section__next">
        Installed? Open your agent in a repository and describe the task, or run{' '}
        <code>/platform-skills:start</code>.{' '}
        <Link to="/using-the-handbook">Using the handbook</Link> has the first five minutes.
      </p>
    </section>
  );
}

export default function Home(): ReactNode {
  const {siteConfig} = useDocusaurusContext();
  return (
    <Layout title={siteConfig.title} description={siteConfig.tagline}>
      <main>
        <Hero />
        <UsageSteps />
        <InstallSection />
        <ProblemStatement />
        <StarScenarios />
        <GovernanceSection />
        <FeatureStrip />
      </main>
    </Layout>
  );
}

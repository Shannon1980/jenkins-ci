# Jenkins on Railway — single-service CI/CD for Shannon's portfolio
#
# Build:  docker build -t repo-commander-jenkins ./jenkins
# Run:    docker run -p 8080:8080 -v jenkins_home:/var/jenkins_home \
#           -e JENKINS_ADMIN_USER=admin \
#           -e JENKINS_ADMIN_PASSWORD=secret \
#           -e GITHUB_TOKEN=ghp_... \
#           repo-commander-jenkins

FROM jenkins/jenkins:lts-jdk17

# ── Skip the interactive setup wizard ─────────────────────────────────────────
ENV JAVA_OPTS="-Djenkins.install.runSetupWizard=false \
               -Dorg.jenkinsci.plugins.durabletask.BourneShellScript.HEARTBEAT_CHECK_INTERVAL=86400"

# ── JCasC — point to our config file ─────────────────────────────────────────
ENV CASC_JENKINS_CONFIG=/usr/share/jenkins/ref/jenkins.yaml

# ── Install plugins listed in plugins.txt ─────────────────────────────────────
COPY plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt

# ── Copy JCasC config ─────────────────────────────────────────────────────────
COPY jenkins.yaml /usr/share/jenkins/ref/jenkins.yaml

# Switch to root to install system packages
USER root

# ── Node.js 22 + pnpm ─────────────────────────────────────────────────────────
RUN curl -fsSL https://deb.nodesource.com/setup_22.x | bash - \
    && apt-get install -y nodejs \
    && npm install -g pnpm@latest \
    && node --version && npm --version && pnpm --version

# ── Python 3 + pip ────────────────────────────────────────────────────────────
# Use the distro-default python3 (3.13 on Debian Trixie, the Jenkins LTS base).
# Avoid pinning to python3.11 which is not available on Trixie.
RUN apt-get update && apt-get install -y python3 python3-pip python3-venv \
    && python3 --version

# ── Playwright system deps + git ──────────────────────────────────────────────
# Browsers are installed per-job (playwright install) to keep the image lean;
# system libs must be present at build time.
# libasound2t64 is the Trixie rename of libasound2.
RUN apt-get install -y --no-install-recommends \
        git \
        libnss3 libnspr4 libdbus-1-3 libatk1.0-0 libatk-bridge2.0-0 \
        libcups2 libxcomposite1 libxdamage1 libxfixes3 libxrandr2 \
        libgbm1 libxkbcommon0 libasound2t64 libpango-1.0-0 libcairo2 \
        libatspi2.0-0 libwayland-client0 fonts-liberation xvfb \
    && rm -rf /var/lib/apt/lists/*

# Switch back to Jenkins user
USER jenkins

# ── Expose Jenkins web + agent ports ──────────────────────────────────────────
EXPOSE 8080 50000

# Health check — Railway uses this to decide when the service is ready
HEALTHCHECK --interval=30s --timeout=10s --start-period=120s --retries=5 \
    CMD curl -fsS http://localhost:8080/login > /dev/null || exit 1

# syntax=docker/dockerfile:1
# Pascal's MCP server (../README.md). Upstream publishes the editor as an image but not the MCP
# server. The CLI's npm tarball carries it as a self-contained bundle, the same file that
# `pascal mcp connect` runs on a laptop, so this image only adds that to Node.
FROM node:22.23.4-alpine@sha256:0e1754758c2df4cfa3e68d59e2e1b7374bb7fd9ea6328eaaacf15cc934af8202
ADD --checksum=sha256:f3abeb4838f6328444cb36a051ef88f462fd66d3027672f8139dca655791d00d \
    https://registry.npmjs.org/@pascal-app/cli/-/cli-1.0.6.tgz /tmp/cli.tgz
RUN mkdir /app && tar -xzf /tmp/cli.tgz -C /app --strip-components=1 && rm /tmp/cli.tgz
USER 1000
EXPOSE 8080
ENTRYPOINT ["node", "/app/dist/services/pascal-mcp.mjs"]
CMD ["--http", "--host", "0.0.0.0", "--port", "8080"]

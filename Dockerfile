# Stage 1: Build the client
FROM node:24-alpine@sha256:deb5d6677935319519001805859a80efb24b45a7e9e291f574809f3b938eba6f AS client-builder

WORKDIR /app

# Copy root package.json and package-lock.json
COPY package.json package-lock.json ./
# Copy the entire packages directory
COPY packages packages

# Install dependencies for all workspaces
RUN npm ci

WORKDIR /app/packages/client

COPY packages/client/src ./src
COPY packages/client/index.html .
COPY packages/client/public ./public
COPY packages/client/tsconfig.json .
COPY packages/client/tsconfig.app.json .
COPY packages/client/tsconfig.node.json .
COPY packages/client/vite.config.ts .
COPY packages/client/eslint.config.js .
# Baked into the bundle at build time (public — never pass a token here)
ARG VITE_BACKEND_URL
ARG VITE_PLEX_URL
ENV VITE_BACKEND_URL=$VITE_BACKEND_URL VITE_PLEX_URL=$VITE_PLEX_URL
RUN npm run build

# Stage 2: Build the server
FROM node:24-alpine@sha256:deb5d6677935319519001805859a80efb24b45a7e9e291f574809f3b938eba6f AS server-builder

WORKDIR /app

# Copy root package.json and package-lock.json
COPY package.json package-lock.json ./
# Copy the entire packages directory
COPY packages packages

# Install dependencies for all workspaces
RUN npm ci

WORKDIR /app/packages/server

COPY packages/server/src ./src
COPY packages/server/tsconfig.json .
COPY packages/server/jest.config.js .
RUN npm run build

# Stage 3: Final image, server runtime only
FROM node:24-alpine@sha256:deb5d6677935319519001805859a80efb24b45a7e9e291f574809f3b938eba6f

WORKDIR /app
ENV NODE_ENV=production

COPY package.json package-lock.json ./
COPY packages/client/package.json ./packages/client/package.json
COPY packages/server/package.json ./packages/server/package.json
# Nothing installs packages at run time, so the bundled package managers go too
# busybox fixes reach Alpine before the Node image is rebuilt
RUN apk add --no-cache --upgrade busybox ssl_client \
    && npm ci --omit=dev --workspace=server \
    && rm -rf /root/.npm /opt/yarn* /usr/local/lib/node_modules /usr/local/bin/npm /usr/local/bin/npx \
      /usr/local/bin/corepack /usr/local/bin/yarn /usr/local/bin/yarnpkg

COPY --from=server-builder /app/packages/server/dist ./packages/server/dist
COPY --from=client-builder /app/packages/client/dist ./packages/client/dist

# Expose the port the app runs on
EXPOSE 3001

# Command to run the application
CMD ["node", "packages/server/dist/index.js"]

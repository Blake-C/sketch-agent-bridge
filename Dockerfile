FROM node:24-alpine@sha256:116b800c3754b440ee0aa3ed2f20f5bf3d99a554bfd9adeea09ea8017f6e85f5
ARG TARGETARCH
# The version and sums match @pnpm/exe.linux-*-musl in pnpm-lock.yaml. Update all three when pnpm changes.
ARG PNPM_VERSION=12.27.0
ARG PNPM_SHA512_ARM64=49945fd01ee877a4db981fd26b92cbdc0e0676bb489475c73769221d8e3c42b0037e9b746c7b79c1f0c92d0d5738a67cb3f0d598d6b50b0cef700dc658c3149c
ARG PNPM_SHA512_AMD64=ff7087a52e2356524c00753709516cdd805554e4b8d19081beb35b7ce7ea63e2a708efbfa6316a071ce48e621754ffa6b6677c789308b09b7fc2979aeea7a7c2
RUN apk add --no-cache git \
	&& case "$TARGETARCH" in \
		arm64) arch=arm64 sum=$PNPM_SHA512_ARM64 ;; \
		amd64) arch=x64 sum=$PNPM_SHA512_AMD64 ;; \
		*) echo "No pinned pnpm build for architecture '$TARGETARCH'" >&2 && exit 1 ;; \
	esac \
	&& cd /tmp \
	&& tarball=$(npm pack "@pnpm/exe.linux-$arch-musl@$PNPM_VERSION" --silent) \
	&& echo "$sum  $tarball" | sha512sum -c - \
	&& tar xzf "$tarball" -C /usr/local/bin --strip-components=1 package/pnpm \
	&& rm -rf "$tarball" /root/.npm \
	&& mkdir -p /repo/node_modules && chown -R node:node /repo
WORKDIR /repo
USER node

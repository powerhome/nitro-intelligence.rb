ARG RUBY_VERSION
FROM ruby:${RUBY_VERSION}-bookworm
# renovate: datasource=rubygems depName=bundler versioning=ruby
ARG BUNDLER_VERSION=4.1.2
ENV BUNDLER_VERSION=${BUNDLER_VERSION}
RUN gem install --no-document bundler -v "$BUNDLER_VERSION"
WORKDIR /work

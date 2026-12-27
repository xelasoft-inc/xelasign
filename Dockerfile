FROM ruby:4.0.10-alpine@sha256:2683bb75460193a2a7c3bb63189929587a224bcdeeb01247361350a588969208 AS base

FROM base AS download

WORKDIR /fonts

RUN apk --no-cache add wget unzip && \
    wget -q https://github.com/satbyy/go-noto-universal/releases/download/v7.0/GoNotoKurrent-Regular.ttf && \
    wget -q https://github.com/satbyy/go-noto-universal/releases/download/v7.0/GoNotoKurrent-Bold.ttf && \
    wget -q https://raw.githubusercontent.com/impallari/DancingScript/09b7abf420f296894dc6c878e7b0da4f9f8d27a6/fonts/DancingScript-Regular.otf && \
    wget -q https://raw.githubusercontent.com/impallari/DancingScript/09b7abf420f296894dc6c878e7b0da4f9f8d27a6/OFL.txt && \
    wget -q https://raw.githubusercontent.com/notofonts/noto-fonts/ffebf8c1ee449e544955a7e813c54f9b73848eac/LICENSE && \
    wget -q -O /model.onnx "https://github.com/docusealco/fields-detection/releases/download/2.0.0/model_704_int8.onnx" && \
    echo '2f2cee5fbb2403df352ca2005247f6c4faa70f3086ebd31b6c62308b5f2f9865  GoNotoKurrent-Regular.ttf' | sha256sum -c - && \
    echo '6f5ab7b16acedeac76625f75159d9d303be85b291d47376760a1c9f87802853e  GoNotoKurrent-Bold.ttf' | sha256sum -c - && \
    echo 'd71f864af9c13eeb740230fd67309c2390a902dba2326ae06f2275ca52663c6a  DancingScript-Regular.otf' | sha256sum -c - && \
    echo '6f090277c00af96651ce6dbcc38ff1591047a3bffef486e80b6a32e8276a8201  OFL.txt' | sha256sum -c - && \
    echo '0dab92d0544f7b233403f14b84a663bdbfa746982eda629e7f4f9ffe1b036feb  LICENSE' | sha256sum -c - && \
    echo 'a0a92ef7f50b6e5c707b7da9c59977bc7c9e9d8f85542bd75169c693f5efa4da  /model.onnx' | sha256sum -c - && \
    wget -q -O pdfium-linux.zip "https://github.com/docusealco/pdfium-binaries/releases/download/20260920/pdfium-musl-$(uname -m).zip" && \
    case "$(uname -m)" in \
      x86_64)  echo "bbca8a648dbd1ba81f9c6c223f21dc394cf1ad381c6c17d60c6dcc4a7d3a2ae0  pdfium-linux.zip" ;; \
      aarch64) echo "73b72ed79b9bfdd494dee7e863482c24971a8d4b11f6cd1289aa170d31304a1f  pdfium-linux.zip" ;; \
    esac | sha256sum -c - && \
    mkdir -p /pdfium-linux && \
    unzip -q pdfium-linux.zip -d /pdfium-linux

FROM base AS gems

ENV RAILS_ENV=production
ENV VIPS_BLOCK_UNTRUSTED=1 VIPS_MAX_COORD=17000
ENV BUNDLE_WITHOUT="development:test" BUNDLE_FROZEN=true BUNDLER_VERSION=4.0.26
ENV OPENSSL_CONF=/etc/openssl_legacy.cnf

WORKDIR /app

RUN apk upgrade --no-cache ca-certificates-bundle && \
    apk add --no-cache libpq vips redis onnxruntime leptonica jemalloc font-liberation font-carlito && \
    rm -f /usr/bin/onnx_test_runner /usr/bin/onnxruntime_test

RUN addgroup -g 2000 docuseal && adduser -u 2000 -G docuseal -s /bin/sh -D -h /home/docuseal docuseal

RUN echo $'.include = /etc/ssl/openssl.cnf\n\
\n\
[provider_sect]\n\
default = default_sect\n\
legacy = legacy_sect\n\
\n\
[default_sect]\n\
activate = 1\n\
\n\
[legacy_sect]\n\
activate = 1' >> /etc/openssl_legacy.cnf

COPY --chown=docuseal:docuseal ./Gemfile ./Gemfile.lock ./

RUN wget -q -O bundler.gem "https://rubygems.org/gems/bundler-${BUNDLER_VERSION}.gem" && \
    echo 'c003439311340ad9156e8a597fd72b477fb4684d102f2f1d9ee68ce4ea39c038  bundler.gem' | sha256sum -c - && \
    gem install --local --no-document bundler.gem && rm bundler.gem && \
    ruby -rbundler -e 'abort unless Bundler::VERSION == ENV.fetch("BUNDLER_VERSION")' && \
    apk add --no-cache --virtual .build-deps build-base git libpq-dev yaml-dev && \
    bundle install --jobs 4 --retry 3 && \
    apk del --no-cache .build-deps && \
    rm -rf ~/.bundle /usr/local/bundle/cache && \
    ruby -e "puts Dir['/usr/local/bundle/**/{spec,rdoc,resources/shared,resources/collation,resources/locales,resources/unicode_data/properties}'] + Dir['/usr/local/bundle/gems/*/{test,tests,examples,sample,misc,doc,docs}'] + Dir['/usr/local/bundle/gems/*/ext/**/*.{c,h,o,S}']" | xargs rm -rf && \
    ln -sf /usr/lib/libonnxruntime.so.1 $(ruby -e "print Dir[Gem::Specification.find_by_name('onnxruntime').gem_dir + '/vendor/*.so'].first")

FROM gems AS webpack

ENV NODE_ENV=production

RUN apk add --no-cache nodejs yarn git build-base

COPY ./package.json ./yarn.lock ./
COPY .github/workflows/prepare-htmlflow.sh ./
RUN sh prepare-htmlflow.sh

RUN yarn install --frozen-lockfile --non-interactive --network-timeout 120000 && yarn cache clean

COPY ./bin/shakapacker ./bin/shakapacker
COPY ./config/webpack ./config/webpack
COPY ./config/shakapacker.yml ./config/shakapacker.yml
COPY ./postcss.config.js ./postcss.config.js
COPY ./tailwind.config.js ./tailwind.config.js
COPY ./tailwind.form.config.js ./tailwind.form.config.js
COPY ./tailwind.dynamic.config.js ./tailwind.dynamic.config.js
COPY ./tailwind.application.config.js ./tailwind.application.config.js
COPY ./app/javascript ./app/javascript
COPY ./app/views ./app/views

RUN ./bin/shakapacker

FROM gems AS app

COPY --chown=docuseal:docuseal ./bin ./bin
COPY --chown=docuseal:docuseal ./app ./app
COPY --chown=docuseal:docuseal ./config ./config
COPY --chown=docuseal:docuseal ./db/migrate ./db/migrate
COPY --chown=docuseal:docuseal ./log ./log
COPY --chown=docuseal:docuseal ./lib ./lib
COPY --chown=docuseal:docuseal ./public ./public
COPY --chown=docuseal:docuseal ./tmp ./tmp
COPY --chown=docuseal:docuseal LICENSE LICENSE_ADDITIONAL_TERMS README.md Rakefile config.ru .version ./
RUN if ! test -s .version; then echo '3.4.4-xelasign' > .version; fi && \
    cp -p .version public/version && chmod 0644 .version public/version

COPY --chown=docuseal:docuseal --from=download /fonts/GoNotoKurrent-Regular.ttf /fonts/GoNotoKurrent-Bold.ttf /fonts/DancingScript-Regular.otf /fonts/OFL.txt /fonts/LICENSE /fonts/
COPY --from=download /pdfium-linux/lib/libpdfium.so /usr/lib/libpdfium.so
COPY --from=download /pdfium-linux/licenses/ /usr/lib/libpdfium-licenses/
COPY --chown=docuseal:docuseal --from=download /model.onnx /app/tmp/model.onnx
COPY --chown=docuseal:docuseal --from=webpack /app/public/packs ./public/packs

RUN mkdir -p /app/public/fonts && ln -s /fonts/DancingScript-Regular.otf /app/public/fonts/ && \
    mkdir -p /usr/share/fonts/noto/bold && ln -s /fonts/GoNotoKurrent-Regular.ttf /usr/share/fonts/noto/ && ln -s /fonts/GoNotoKurrent-Bold.ttf /usr/share/fonts/noto/bold/ && fc-cache -f && \
    bundle exec bootsnap precompile -j 1 --gemfile app/ lib/ && \
    chown -R docuseal:docuseal /app/tmp/cache

WORKDIR /data/docuseal
ENV HOME=/home/docuseal
ENV WORKDIR=/data/docuseal
# ENV LD_PRELOAD=/usr/lib/libjemalloc.so.2
ENV MALLOC_CONF=dirty_decay_ms:1000,narenas:2,background_thread:true

EXPOSE 3000
CMD ["/app/bin/bundle", "exec", "puma", "-C", "/app/config/puma.rb", "--dir", "/app"]

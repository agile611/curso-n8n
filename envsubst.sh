#!/bin/sh
# Entrypoint script for nginx that substitutes environment variables in config template

set -e

# Get LAB_HOST from environment (required)
if [[ -z "${LAB_HOST:-}" ]]; then
    echo "ERROR: LAB_HOST environment variable is required" >&2
    exit 1
fi

# Export for envsubst
export LAB_HOST

# Substitute variables in template and generate nginx.conf
envsubst '${LAB_HOST}' < /etc/nginx/nginx.conf.template > /etc/nginx/nginx.conf

# Execute nginx
exec nginx -g 'daemon off;'
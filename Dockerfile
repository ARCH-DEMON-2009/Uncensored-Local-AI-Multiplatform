# Render Dockerfile for Flutter Web with Flutter SDK

# Use a base image with Flutter pre-installed
FROM cirrusci/flutter:stable as builder

# Set working directory
WORKDIR /app

# Install dependencies
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get

# Copy app source code
COPY . .

# Build Flutter web release
RUN flutter build web --release

# Production stage - use Nginx to serve the built web app
FROM nginx:alpine

# Copy the built web files from builder stage
COPY --from=builder /app/build/web /usr/share/nginx/html

# Copy custom nginx config if needed
# COPY nginx.conf /etc/nginx/conf.d/default.conf

# Expose port 80
EXPOSE 8080

# Start Nginx
CMD ["nginx", "-g", "daemon off;"]
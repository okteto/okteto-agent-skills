FROM golang:1.27-alpine AS build
WORKDIR /src
COPY go.mod *.go ./
RUN go build -o /bin/inventory .

FROM alpine:3.23
COPY --from=build /bin/inventory /bin/inventory
CMD ["inventory"]

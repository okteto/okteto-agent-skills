FROM golang:1.27-alpine AS build
WORKDIR /src
COPY go.mod *.go ./
RUN go build -o /bin/orders .

FROM alpine:3.23
COPY --from=build /bin/orders /bin/orders
CMD ["orders"]

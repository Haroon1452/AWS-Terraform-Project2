
const http = require("node:http");
const { version } = require("./package.json");

const PORT = process.env.PORT || 3000;

const server = http.createServer((req, res) => {
  res.setHeader("Content-Type", "application/json");

  if (req.url === "/" && req.method === "GET") {
    res.writeHead(200);
    res.end(JSON.stringify({
      application: "AWS CI/CD Portfolio API",
      version: version,
      message: "Application deployed successfully through CI/CD"
    }));
    return;
  }

  if (req.url === "/health" && req.method === "GET") {
    res.writeHead(200);
    res.end(JSON.stringify({
      status: "healthy",
      service: "cicd-app"
    }));
    return;
  }

  res.writeHead(404);
  res.end(JSON.stringify({
    error: "Route not found"
  }));
});

if (require.main === module) {
  server.listen(PORT, () => {
    console.log(`Server running on port ${PORT}`);
  });
} else {
  server.listen(0);
}

module.exports = server;

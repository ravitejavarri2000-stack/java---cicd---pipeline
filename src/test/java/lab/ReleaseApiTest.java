package lab;

import com.sun.net.httpserver.HttpServer;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.assertEquals;

class ReleaseApiTest {
    @Test
    void healthyReleaseReturns200() throws Exception {
        assertHealth(true, 200, "{\"status\":\"UP\"}");
    }

    @Test
    void unhealthyReleaseReturns503() throws Exception {
        assertHealth(false, 503, "{\"status\":\"DOWN\"}");
    }

    private void assertHealth(boolean healthy, int status, String body) throws Exception {
        HttpServer server = ReleaseApi.start(0, healthy);
        try (HttpClient client = HttpClient.newHttpClient()) {
            URI uri = URI.create("http://127.0.0.1:" + server.getAddress().getPort() + "/health");
            HttpRequest request = HttpRequest.newBuilder(uri).timeout(Duration.ofSeconds(5)).build();
            HttpResponse<String> response = client.send(request, HttpResponse.BodyHandlers.ofString());
            assertEquals(status, response.statusCode());
            assertEquals(body, response.body());
        } finally {
            server.stop(0);
        }
    }
}

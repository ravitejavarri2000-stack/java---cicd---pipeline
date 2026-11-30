# Java CI/CD pipeline

Push to GitHub → Jenkins → Maven and JUnit → SonarQube quality gate → Docker image → container registry → deployment → HTTP health check.

The sample Java 21 service returns HTTP 200 and `{"status":"UP"}` at `GET /health`. It returns HTTP 503 when started with `SIMULATE_UNHEALTHY=true`. Maven packages an executable JAR and generates JaCoCo coverage. SonarQube uses that report and blocks the release if its quality gate fails.

## 1. Push the project to GitHub

Create an empty repository named `java-cicd-pipeline` and choose its visibility. The downloadable project includes the Git history, so extract it before running:

```bash
git remote add origin https://github.com/YOUR-USERNAME/java-cicd-pipeline.git
git push -u origin main
```

## 2. Run the app locally

Install Java 21, Maven 3.9+, Git, Docker, Bash and curl. Use a Linux machine or WSL2 with Docker integration on Windows. Run Jenkins, its shell agent and these commands in the same environment so localhost and Docker refer to the intended staging host.

```bash
mvn -B clean verify
java -jar target/release-api.jar
# In another terminal:
curl -i http://127.0.0.1:8080/health
```

Stop the standalone Java process when finished. If Jenkins uses port 8080, start the standalone app with `PORT=8082 java -jar target/release-api.jar` and check port 8082 instead.

## 3. Configure SonarQube and Jenkins

1. Start SonarQube Community Build on the lab machine. For a disposable local instance, run `docker run -d --name lab-sonarqube -p 127.0.0.1:9000:9000 sonarqube:community`. If it fails to start on Linux, check the SonarQube host requirements and container logs.
2. Open SonarQube at http://127.0.0.1:9000, change its initial admin password, create a project with key `java-cicd-pipeline`, and generate a project analysis token.
3. Install Jenkins LTS with the suggested plugins. Use a trusted local agent labeled `java-docker` with the tools from step 2 on its PATH and working Docker access. Use a Pipeline job with **Pipeline script from SCM**, your GitHub repo URL, branch `*/main`, and script path `Jenkinsfile`. Give Jenkins read access if the repo is private.
4. Set the Jenkins node environment variables `SONAR_HOST_URL=http://127.0.0.1:9000` and `GHCR_IMAGE=ghcr.io/your-lowercase-username/java-cicd-pipeline`. Add the Sonar token as a Secret text credential named `sonar-token`. Add a Username with password credential named `ghcr` with your GitHub username and a classic personal access token with `write:packages`. Keep tokens in Jenkins credentials.
5. Run **Build Now** once to load the pipeline and register its polling trigger. The default target deploys to http://127.0.0.1:8081/health. After the first publish, set the package visibility to Public in GitHub Packages for the public-package pricing. Use a free allowance for the initial small upload and keep paid usage disabled. Jenkins checks GitHub about every five minutes.

## 4. Demonstrate delivery and recovery

- Push a normal change and record the commit SHA, passing test report, quality gate, published image, and HTTP 200 response.
- Temporarily change a JUnit assertion to fail. Push and confirm the Maven stage fails before image publication. Revert that commit and confirm pipeline recovery.
- After a healthy deployment, run **Build with Parameters**, choose `local`, and enable `DEMO_BAD_RELEASE`. The candidate returns HTTP 503. Jenkins removes it, restarts the previous container, checks HTTP 200, and reports the attempted deployment as failed.
- For LinkedIn, show the pipeline stages and the rollback log. Include a GitHub repository link and describe what you observed.

## Optional AWS deployment with ECR and ECS Fargate

AWS compute, storage and networking may incur charges. Check account eligibility and pricing before creating anything. The `local` target keeps all compute on your machine.

1. Create an ECR repository and an ECS cluster in the same AWS region. Configure the Jenkins agent with AWS CLI v2, jq, short-lived credentials and the intended region. Its IAM identity needs ECR push, ECS describe/register/update, and permission to pass the specific ECS execution and task roles. The ECS execution role needs ECR pull permissions.
2. Publish the first image to ECR from your machine to seed the ECS service. Run `mvn -B clean verify` and a successful SonarQube analysis first. Then set `AWS_DEFAULT_REGION` and run these commands with your actual ECR repository URI and authenticated AWS CLI:

   ```bash
   export REVISION="$(git rev-parse HEAD)"
   export IMAGE="ACCOUNT.dkr.ecr.REGION.amazonaws.com/java-cicd-pipeline:$REVISION"
   bash scripts/publish-image.sh ecs
   ```

3. In ECS, create a Linux Fargate task definition using that image, one essential container named `release-api`, port 8080, and an execution role. Match the runtime architecture to the image built by the agent (x86_64 for a typical Intel/AMD laptop). Set the container health-check command to `["CMD","java","-cp","/app/app.jar","lab.HealthProbe"]`. Create a replica service with desired count 1, the ECS rolling deployment controller, and deployment circuit breaker and rollback enabled. Provision networking that lets the task reach ECR. For a short lab in a public subnet, a public IP provides outbound connectivity and can incur a charge. Keep inbound traffic blocked if you use the internal container health probe only. Wait for the initial deployment to become healthy.
4. Set Jenkins node environment variables `AWS_DEFAULT_REGION`, `ECR_IMAGE` (the ECR repository URI without a tag), `ECS_CLUSTER`, and `ECS_SERVICE`. Select `ecs` when running the job. Jenkins pushes the image, registers a new task-definition revision, updates ECS, waits for service stability, and verifies the new revision is active. ECS uses the container health probe and can roll back to the previous completed deployment.
5. After the lab, scale down and delete the ECS service, then remove the job's other AWS resources you created for this lab, including the ECR repository and any networking or log resources. Check the account for ongoing usage.

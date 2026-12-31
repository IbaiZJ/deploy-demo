# deploy-demo

Five deployment strategies on one computer, with Docker, Docker Compose and nginx as the load balancer. Lab 9 of Applied DevOps.

| Folder | Strategy | How a version is deployed |
|--------|----------|---------------------------|
| [regular](regular) | Stop the old version, start the new one | `./deploy-regular.sh 2.0.0 test`, then `prod` |
| [blue-green](blue-green) | Two environments and one switch | `./deploy-bluegreen.sh 2.0.0` |
| [canary](canary) | A small share of the traffic, which grows | `./canary-rollout.sh 2.0.0` |
| [rolling](rolling) | One instance after another | `./rolling.sh deploy 2.0.0` |
| [ab-testing](ab-testing) | Two variants, to compare a business metric | `docker compose up -d` |

`app` is the demo application. `probe.sh` acts as a user: it sends requests and shows which version answers.

## Build the images

```bash
docker build -t demo-app:1.0.0        --build-arg APP_VERSION=1.0.0 app
docker build -t demo-app:2.0.0        --build-arg APP_VERSION=2.0.0 app
docker build -t demo-app:2.1.0-broken --build-arg APP_VERSION=2.1.0 --build-arg BROKEN_HEALTH=true app
docker build -t demo-app:2.2.0-flaky  --build-arg APP_VERSION=2.2.0 --build-arg FAIL_RATE=0.5 app
```

| Image | Behaviour |
|-------|-----------|
| `1.0.0` | The current version |
| `2.0.0` | A good new version |
| `2.1.0-broken` | Its health check never succeeds |
| `2.2.0-flaky` | Healthy, but half of its requests fail |

The scripts need bash. On Windows, use Git Bash.

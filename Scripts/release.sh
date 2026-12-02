#!/bin/bash
# 새 버전을 릴리즈한다. 보통은 `make release VERSION=x.y.z`로 실행한다.
# 같은 버전을 다시 내려면 (태그·GitHub Release 덮어쓰기) `make release VERSION=x.y.z RETAG=1`
#   (버전이 같으니 이미 설치한 앱의 자동 업데이트는 새 것으로 보지 않음: 다시 설치해야 받음)
#
#   1. Info.plist 버전 변경
#   2. 테스트
#   3. 커밋 + 태그(vX.Y.Z)
#   4. (확인 후) push → GitHub Actions가 빌드해서 GitHub Release에 올림

set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_DIR"

VERSION="${1:-}"
if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "사용법: make release VERSION=1.2.3" >&2
    exit 1
fi
TAG="v$VERSION"

BRANCH="$(git branch --show-current)"
if [[ "$BRANCH" != "main" ]]; then
    echo "main 브랜치에서만 릴리즈할 수 있습니다 (현재: $BRANCH)" >&2
    exit 1
fi
if [[ -n "$(git status --porcelain)" ]]; then
    echo "커밋하지 않은 변경 사항이 있습니다. 먼저 커밋하세요." >&2
    exit 1
fi
RETAG="${RETAG:-}"
if git rev-parse "$TAG" >/dev/null 2>&1 && [[ "$RETAG" != "1" ]]; then
    echo "$TAG 태그가 이미 있습니다. 덮어쓰려면: make release VERSION=$VERSION RETAG=1" >&2
    exit 1
fi

CURRENT="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)"
echo "🏷  $CURRENT → $VERSION"

echo "🧪 테스트 중..."
swift test

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" Resources/Info.plist
git add Resources/Info.plist
git commit -q -m "Release $TAG" || true   # 버전이 이미 같으면 커밋할 게 없음
git tag -fa "$TAG" -m "Release $TAG"
echo "✅ 커밋 및 태그 생성: $TAG"

read -r -p "origin에 push해서 GitHub Release를 만들까요? [y/N] " answer
if [[ "$answer" =~ ^[Yy]$ ]]; then
    if [[ "$RETAG" == "1" ]]; then
        # 같은 이름의 GitHub Release가 있으면 Actions의 gh release create가 실패하므로 먼저 지움 (태그는 아래에서 옮김)
        gh release delete "$TAG" -y 2>/dev/null || true
        git push origin main
        git push -f origin "$TAG"
    else
        git push origin main "$TAG"
    fi
    echo "🚀 push 완료. 빌드 진행 상황: gh run watch  /  결과: gh release view $TAG --web"
else
    echo "push하지 않았습니다. 나중에: git push origin main $TAG"
    echo "취소하려면: git tag -d $TAG && git reset --hard HEAD~1"
fi

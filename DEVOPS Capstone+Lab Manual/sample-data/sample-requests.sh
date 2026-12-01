#!/bin/bash
# sample API calls - change URL to http://<minikube-ip>:30080 for kubernetes
URL=${1:-http://localhost:5000}

curl -s $URL/health; echo
curl -s $URL/version; echo
curl -s $URL/api/books; echo

# add a book
curl -s -X POST $URL/api/books -H "Content-Type: application/json" \
  -d '{"title": "Site Reliability Engineering", "author": "Google"}'; echo

# issue book 1 to a student
curl -s -X POST $URL/api/books/1/issue -H "Content-Type: application/json" \
  -d '{"student": "Rahul Sharma"}'; echo

# try to issue it again (should give 409)
curl -s -X POST $URL/api/books/1/issue -H "Content-Type: application/json" \
  -d '{"student": "Priya Verma"}'; echo

# return it
curl -s -X POST $URL/api/books/1/return; echo

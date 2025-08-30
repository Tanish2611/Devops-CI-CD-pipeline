# ===== Image / deploy vars (unchanged) =====
IMAGE_REG ?= ghcr.io
IMAGE_REPO ?= benc-uk/python-demoapp
IMAGE_TAG ?= latest

AZURE_RES_GROUP ?= temp-demoapps
AZURE_REGION ?= uksouth
AZURE_SITE_NAME ?= pythonapp-$(shell git rev-parse --short HEAD)

# Used by `test-api` target
TEST_HOST ?= localhost:5000

# Project layout
SRC_DIR := src

.PHONY: help lint lint-fix image push run deploy undeploy clean test test-report test-api venv .EXPORT_ALL_VARIABLES
.DEFAULT_GOAL := help

# ===== Cross-platform venv/python detection =====
VENV_DIR := $(SRC_DIR)/.venv

ifeq ($(OS),Windows_NT)
PY_SYS   := python
VENV_PY  := $(VENV_DIR)/Scripts/python.exe
else
PY_SYS   := python3
VENV_PY  := $(VENV_DIR)/bin/python
endif

PIP     := "$(VENV_PY)" -m pip
PYTEST  := "$(VENV_PY)" -m pytest
BLACK   := "$(VENV_PY)" -m black
FLAKE8  := "$(VENV_PY)" -m flake8

# ===== Help =====
help:  ## 💬 This help message
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-20s\033[0m %s\n", $$1, $$2}'

# ===== Lint =====
lint: venv  ## 🔎 Lint & format, will not fix but sets exit code on error
	$(BLACK) --check $(SRC_DIR)
	$(FLAKE8) src/app/
	$(FLAKE8) src/run.py

lint-fix: venv  ## 📜 Lint & format, will try to fix errors and modify code
	$(BLACK) $(SRC_DIR)

# ===== Image & push =====
image:  ## 🔨 Build container image from Dockerfile
	docker build . --file build/Dockerfile --tag $(IMAGE_REG)/$(IMAGE_REPO):$(IMAGE_TAG)

push:  ## 📤 Push container image to registry
	docker push $(IMAGE_REG)/$(IMAGE_REPO):$(IMAGE_TAG)

# ===== Run app =====
run: venv  ## 🏃 Run the server locally using Python & Flask
	"$(VENV_PY)" src/run.py

# ===== Azure deploy (unchanged) =====
deploy:  ## 🚀 Deploy to Azure Web App
	az group create --resource-group $(AZURE_RES_GROUP) --location $(AZURE_REGION) -o table
	az deployment group create --template-file deploy/webapp.bicep \
		--resource-group $(AZURE_RES_GROUP) \
		--parameters webappName=$(AZURE_SITE_NAME) \
		--parameters webappImage=$(IMAGE_REG)/$(IMAGE_REPO):$(IMAGE_TAG) -o table
	@echo "### 🚀 Web app deployed to https://$(AZURE_SITE_NAME).azurewebsites.net/"

undeploy:  ## 💀 Remove from Azure
	@echo "### WARNING! Going to delete $(AZURE_RES_GROUP) 😲"
	az group delete -n $(AZURE_RES_GROUP) -o table --no-wait

# ===== Tests =====
test: venv  ## 🎯 Unit tests for Flask app
	$(PYTEST) -v

test-report: venv  ## 🎯 Unit tests for Flask app (with report output)
	$(PYTEST) -v --junitxml=test-results.xml

test-api: .EXPORT_ALL_VARIABLES  ## 🚦 Run integration API tests, server must be running
	cd tests \
	&& npm install newman \
	&& ./node_modules/.bin/newman run ./postman_collection.json --env-var apphost=$(TEST_HOST)

# ===== Clean =====
clean:  ## 🧹 Clean up project
	- rm -rf $(SRC_DIR)/.venv
	- rm -rf tests/node_modules
	- rm -rf tests/package*
	- rm -rf test-results.xml
	- rm -rf $(SRC_DIR)/app/__pycache__
	- rm -rf $(SRC_DIR)/app/tests/__pycache__
	- rm -rf .pytest_cache
	- rm -rf $(SRC_DIR)/.pytest_cache
	- if exist "$(SRC_DIR)\.venv" rmdir /S /Q "$(SRC_DIR)\.venv"
	- if exist "tests\node_modules" rmdir /S /Q "tests\node_modules"
	- if exist "test-results.xml" del /Q "test-results.xml"
	- if exist ".pytest_cache" rmdir /S /Q ".pytest_cache"
	- if exist "$(SRC_DIR)\.pytest_cache" rmdir /S /Q "$(SRC_DIR)\.pytest_cache"

# ===== Venv bootstrap (portable) =====
venv: $(VENV_DIR)/touchfile

$(VENV_DIR)/touchfile: $(SRC_DIR)/requirements.txt
	$(PY_SYS) -m venv "$(VENV_DIR)"
	$(PIP) install -Ur "$(SRC_DIR)/requirements.txt"
	@echo ok > "$(VENV_DIR)/touchfile"

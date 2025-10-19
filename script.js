// FiveM Crafting System NUI Script
class CraftingUI {
    constructor() {
        this.isVisible = false;
        this.playerData = {
            level: 1,
            xp: 0,
            nextXP: 100
        };
        this.recipes = {};
        this.currentLevel = 1;
        this.availableLevels = [];
        this.craftingInProgress = false;
        this.craftingTimer = null;
        
        this.init();
    }

    init() {
        this.bindEvents();
        this.setupMessageListener();
        console.log('[CRAFTING] UI Initialized');
    }

    bindEvents() {
        // Close button
        const closeBtn = document.getElementById('close-btn');
        if (closeBtn) {
            closeBtn.addEventListener('click', () => {
                console.log('[CRAFTING] Close button clicked');
                this.closeUI();
            });
        }

        // Cancel crafting
        const cancelBtn = document.getElementById('cancel-craft');
        if (cancelBtn) {
            cancelBtn.addEventListener('click', () => {
                console.log('[CRAFTING] Cancel crafting clicked');
                this.cancelCrafting();
            });
        }

        // ESC key listener
        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape' && this.isVisible) {
                console.log('[CRAFTING] ESC key pressed');
                if (this.craftingInProgress) {
                    this.cancelCrafting();
                } else {
                    this.closeUI();
                }
            }
        });

        // Prevent context menu
        document.addEventListener('contextmenu', (e) => {
            e.preventDefault();
        });
    }

    setupMessageListener() {
        // Listen for messages from FiveM
        window.addEventListener('message', (event) => {
            const data = event.data;
            console.log('[CRAFTING] Received message:', data);
            
            try {
                switch (data.action) {
                    case 'openUI':
                        this.openUI(data.playerData, data.recipes);
                        break;
                    case 'closeUI':
                        this.closeUI();
                        break;
                    case 'updateProgress':
                        this.updatePlayerProgress(data.playerData);
                        break;
                    case 'startCrafting':
                        this.startCraftingProgress(data.recipe, data.duration);
                        break;
                    case 'stopCrafting':
                        this.stopCraftingProgress(data.success, data.message);
                        break;
                    case 'updateInventory':
                        this.updateRecipeAvailability(data.inventory);
                        break;
                }
            } catch (error) {
                console.error('[CRAFTING] Error handling message:', error);
            }
        });
    }

    openUI(playerData, recipes) {
        console.log('[CRAFTING] Opening UI with data:', playerData, recipes);
        
        if (!playerData || !recipes) {
            console.error('[CRAFTING] Invalid data received');
            return;
        }

        this.playerData = playerData;
        this.recipes = recipes;
        this.isVisible = true;
        
        const container = document.getElementById('crafting-container');
        if (container) {
            container.classList.remove('hidden');
            container.style.display = 'block';
        }
        
        this.updatePlayerProgress(playerData);
        this.generateLevelTabs();
        this.showRecipesForLevel(this.currentLevel);
    }

    closeUI() {
        console.log('[CRAFTING] Closing UI');
        this.isVisible = false;
        
        const container = document.getElementById('crafting-container');
        if (container) {
            container.classList.add('hidden');
            container.style.display = 'none';
        }
        
        // Send close message to Lua
        this.post('closeUI', {});
    }

    updatePlayerProgress(playerData) {
        if (!playerData) return;
        
        this.playerData = playerData;
        
        const levelEl = document.getElementById('player-level');
        const currentXpEl = document.getElementById('current-xp');
        const nextXpEl = document.getElementById('next-xp');
        const xpProgress = document.getElementById('xp-progress');
        
        if (levelEl) levelEl.textContent = playerData.level;
        if (currentXpEl) currentXpEl.textContent = playerData.xp;
        if (nextXpEl) nextXpEl.textContent = playerData.nextXP || 'MAX';
        
        // Update XP bar
        if (xpProgress) {
            if (playerData.nextXP) {
                const percentage = Math.min((playerData.xp / playerData.nextXP) * 100, 100);
                xpProgress.style.width = `${percentage}%`;
            } else {
                xpProgress.style.width = '100%';
            }
        }

        // Refresh recipes if UI is open
        if (this.isVisible) {
            this.generateLevelTabs();
            this.showRecipesForLevel(this.currentLevel);
        }
    }

    generateLevelTabs() {
        const tabsContainer = document.getElementById('level-tabs-container');
        if (!tabsContainer) return;
        
        tabsContainer.innerHTML = '';
        
        // Get available levels from recipes
        const levels = new Set();
        Object.values(this.recipes).forEach(recipe => {
            levels.add(recipe.level || 1);
        });
        
        this.availableLevels = Array.from(levels).sort((a, b) => a - b);
        
        // Ensure current level is valid
        if (!this.availableLevels.includes(this.currentLevel)) {
            this.currentLevel = this.availableLevels.find(level => this.playerData.level >= level) || this.availableLevels[0] || 1;
        }
        
        this.availableLevels.forEach(level => {
            const tab = document.createElement('div');
            tab.className = 'level-tab';
            
            const isLocked = this.playerData.level < level;
            const isActive = level === this.currentLevel;
            
            if (isLocked) {
                tab.classList.add('locked');
                tab.innerHTML = `Level ${level} <i class="fas fa-lock"></i>`;
            } else {
                tab.textContent = `Level ${level}`;
                if (isActive) {
                    tab.classList.add('active');
                }
            }
            
            if (!isLocked) {
                tab.addEventListener('click', () => {
                    this.switchToLevel(level);
                });
            }
            
            tabsContainer.appendChild(tab);
        });
    }

    switchToLevel(level) {
        if (this.playerData.level < level) return;
        
        this.currentLevel = level;
        
        // Update tab states
        document.querySelectorAll('.level-tab').forEach((tab, index) => {
            tab.classList.remove('active');
            if (this.availableLevels[index] === level) {
                tab.classList.add('active');
            }
        });
        
        this.showRecipesForLevel(level);
    }

    showRecipesForLevel(level) {
        const recipesGrid = document.getElementById('recipes-grid');
        if (!recipesGrid) return;
        
        recipesGrid.innerHTML = '';
        
        // Filter recipes for this level
        const levelRecipes = Object.entries(this.recipes).filter(([key, recipe]) => {
            return (recipe.level || 1) === level;
        });
        
        if (levelRecipes.length === 0) {
            this.showEmptyState(recipesGrid);
            return;
        }
        
        // Sort recipes alphabetically
        levelRecipes.sort(([, a], [, b]) => (a.label || '').localeCompare(b.label || ''));
        
        levelRecipes.forEach(([recipeKey, recipe]) => {
            const card = this.createRecipeCard(recipeKey, recipe);
            recipesGrid.appendChild(card);
        });
    }

    createRecipeCard(recipeKey, recipe) {
        const card = document.createElement('div');
        card.className = 'recipe-card';
        
        const isLocked = this.playerData.level < (recipe.level || 1);
        const canCraft = !isLocked && this.canCraftRecipe(recipe);
        
        if (isLocked) {
            card.classList.add('locked');
        }
        
        // Get item icon
        const iconClass = this.getItemIcon(recipeKey);
        
        card.innerHTML = `
            <div class="recipe-header">
                <div class="recipe-icon">
                    <i class="${iconClass}"></i>
                </div>
                <div class="recipe-info">
                    <h3>${this.escapeHtml(recipe.label || recipeKey)}</h3>
                    <div class="recipe-level">Level ${recipe.level || 1} Required</div>
                </div>
            </div>
            
            <div class="recipe-requirements">
                <h4>Requirements:</h4>
                <div class="requirements-list">
                    ${recipe.requirements.map(req => 
                        `<div class="requirement-item">
                            <i class="fas fa-cube"></i>
                            ${req.count}x ${this.escapeHtml(req.item)}
                        </div>`
                    ).join('')}
                </div>
            </div>
            
            <div class="recipe-output">
                <h4>Output:</h4>
                <div class="output-item">
                    <i class="${this.getItemIcon(recipe.output.item)}"></i>
                    ${recipe.output.count}x ${this.escapeHtml(recipe.output.item)}
                </div>
            </div>
            
            ${recipe.xp ? `
                <div class="recipe-xp">
                    <i class="fas fa-star"></i>
                    <span>+${recipe.xp} XP</span>
                </div>
            ` : ''}
            
            <button class="craft-button" data-recipe="${recipeKey}" ${(!canCraft || isLocked) ? 'disabled' : ''}>
                ${isLocked ? '<i class="fas fa-lock"></i> Locked' : (canCraft ? '<i class="fas fa-hammer"></i> Craft Item' : '<i class="fas fa-exclamation-triangle"></i> Missing Items')}
            </button>
        `;
        
        // Add click event for crafting
        if (canCraft && !isLocked) {
            const craftButton = card.querySelector('.craft-button');
            if (craftButton) {
                craftButton.addEventListener('click', (e) => {
                    e.preventDefault();
                    e.stopPropagation();
                    console.log('[CRAFTING] Craft button clicked for:', recipeKey);
                    this.craftItem(recipeKey, recipe);
                });
            }
        }
        
        return card;
    }

    getItemIcon(itemName) {
        // Map common item names to Font Awesome icons
        const iconMap = {
            'bandage': 'fas fa-band-aid',
            'water': 'fas fa-tint',
            'burger': 'fas fa-hamburger',
            'sprunk': 'fas fa-wine-bottle',
            'oricalkum': 'fas fa-gem',
            'weapon': 'fas fa-gun',
            'ammo': 'fas fa-bullet',
            'armor': 'fas fa-shield-alt',
            'food': 'fas fa-utensils',
            'drink': 'fas fa-glass-whiskey',
            'drug': 'fas fa-pills',
            'tool': 'fas fa-wrench',
            'electronic': 'fas fa-microchip',
            'material': 'fas fa-cubes'
        };
        
        // Check for partial matches
        const lowerName = itemName.toLowerCase();
        for (const [key, icon] of Object.entries(iconMap)) {
            if (lowerName.includes(key)) {
                return icon;
            }
        }
        
        return 'fas fa-box'; // Default icon
    }

    canCraftRecipe(recipe) {
        if (this.playerData.level < (recipe.level || 1)) {
            return false;
        }
        
        // For now, assume they can craft (server will validate)
        return true;
    }

    craftItem(recipeKey, recipe) {
        if (this.craftingInProgress) {
            console.log('[CRAFTING] Already crafting, ignoring request');
            this.showNotification('error', 'Already crafting an item!');
            return;
        }
        
        if (!recipeKey || !recipe) {
            console.error('[CRAFTING] Invalid craft parameters');
            return;
        }
        
        console.log('[CRAFTING] Crafting item:', recipeKey);
        
        // Send craft request to Lua
        this.post('craftItem', {
            recipeKey: recipeKey
        });
    }

    startCraftingProgress(recipe, duration) {
        console.log('[CRAFTING] Starting crafting progress:', recipe.label, duration);
        this.craftingInProgress = true;
        
        const overlay = document.getElementById('crafting-overlay');
        const title = document.getElementById('crafting-title');
        const status = document.getElementById('crafting-status');
        const progressBar = document.getElementById('craft-progress');
        
        if (title) title.textContent = `Crafting ${recipe.label}...`;
        if (status) status.textContent = 'Please wait...';
        if (progressBar) progressBar.style.width = '0%';
        
        if (overlay) {
            overlay.classList.remove('hidden');
            overlay.style.display = 'flex';
        }
        
        // Clear any existing timer
        if (this.craftingTimer) {
            clearInterval(this.craftingTimer);
        }
        
        // Animate progress bar
        let progress = 0;
        const interval = 50; // Update every 50ms
        const increment = (interval / duration) * 100;
        
        this.craftingTimer = setInterval(() => {
            progress += increment;
            if (progress >= 100) {
                progress = 100;
                clearInterval(this.craftingTimer);
                this.craftingTimer = null;
            }
            if (progressBar) {
                progressBar.style.width = `${progress}%`;
            }
        }, interval);
    }

    stopCraftingProgress(success, message) {
        console.log('[CRAFTING] Stopping crafting progress:', success, message);
        this.craftingInProgress = false;
        
        if (this.craftingTimer) {
            clearInterval(this.craftingTimer);
            this.craftingTimer = null;
        }
        
        const overlay = document.getElementById('crafting-overlay');
        const progressBar = document.getElementById('craft-progress');
        
        // Reset progress bar
        if (progressBar) {
            progressBar.style.width = '0%';
        }
        
        // Hide overlay
        if (overlay) {
            overlay.classList.add('hidden');
            overlay.style.display = 'none';
        }
        
        // Refresh the UI to update available recipes
        if (this.isVisible) {
            this.showRecipesForLevel(this.currentLevel);
        }
    }

    cancelCrafting() {
        if (!this.craftingInProgress) {
            return;
        }
        
        console.log('[CRAFTING] Cancelling crafting');
        this.post('cancelCrafting', {});
        this.stopCraftingProgress(false, 'Crafting cancelled');
    }

    showEmptyState(container) {
        container.innerHTML = `
            <div class="empty-state">
                <i class="fas fa-box-open"></i>
                <h3>No recipes available</h3>
                <p>No recipes found for this level.</p>
            </div>
        `;
    }

    showNotification(type, message) {
        console.log('[CRAFTING] Notification:', type, message);
        
        const container = document.getElementById('notification-container') || document.body;
        
        const notification = document.createElement('div');
        notification.className = `notification notification-${type}`;
        notification.innerHTML = `
            <i class="fas fa-${type === 'success' ? 'check-circle' : 'exclamation-triangle'}"></i>
            <span>${this.escapeHtml(message)}</span>
        `;
        
        container.appendChild(notification);
        
        // Animate in
        setTimeout(() => {
            notification.classList.add('show');
        }, 10);
        
        // Remove after 3 seconds
        setTimeout(() => {
            notification.classList.remove('show');
            setTimeout(() => {
                if (notification.parentNode) {
                    notification.parentNode.removeChild(notification);
                }
            }, 300);
        }, 3000);
    }

    escapeHtml(text) {
        const div = document.createElement('div');
        div.textContent = text;
        return div.innerHTML;
    }

    post(action, data) {
        console.log('[CRAFTING] Posting to Lua:', action, data);
        
        // Use the correct NUI callback format for FiveM
        fetch(`https://catdev-craft/${action}`, {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json; charset=UTF-8',
            },
            body: JSON.stringify(data)
        }).then(response => {
            console.log('[CRAFTING] Post response status:', response.status);
            if (!response.ok) {
                console.error('[CRAFTING] Post failed with status:', response.status);
            }
            return response.text();
        }).then(result => {
            console.log('[CRAFTING] Post result:', result);
        }).catch(err => {
            console.error('[CRAFTING] Post error:', err);
        });
    }
}

// Initialize the crafting UI when the page loads
document.addEventListener('DOMContentLoaded', () => {
    console.log('[CRAFTING] DOM loaded, initializing UI');
    window.craftingUI = new CraftingUI();
});

// Also initialize immediately if DOM is already loaded
if (document.readyState !== 'loading') {
    console.log('[CRAFTING] DOM already loaded, initializing UI immediately');
    window.craftingUI = new CraftingUI();
}
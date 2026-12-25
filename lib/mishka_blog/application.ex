# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc """
  The blog's OTP application. It supervises the task supervisor that highlights a post's code blocks,
  the post view counter (`MishkaBlog.Views`) and every mishka_installer plugin the extension ships (`plugins/0`): the dashboard widgets, the
  notification producers, the settings, sidebar, install, SEO, share card, stylesheet and page
  plugins. A plugin registers on the event it listens on once it is supervised here.
  """

  use Application

  @dashboard_widgets [
    MishkaBlog.Dashboard.Widgets.RecentPosts,
    MishkaBlog.Dashboard.Widgets.DraftsScheduled,
    MishkaBlog.Dashboard.Widgets.CommentsModeration,
    MishkaBlog.Dashboard.Widgets.TopPosts,
    MishkaBlog.Dashboard.Widgets.Bloggers
  ]

  @doc """
  The blog's dashboard widget plugins. Each self-registers on the `dashboard:widgets` event, and
  `MishkaBlog.Dashboard.WidgetSettings` walks this same list to register each widget's own settings
  under the Blog tab — so the two can never disagree about which widgets exist.
  """
  @spec dashboard_widgets() :: [module()]
  def dashboard_widgets, do: @dashboard_widgets

  # Notification producers (a tenant and a master publish fire different events) + their Settings
  # toggle (mishka_installer hook plugins).
  @notify_plugins [
    MishkaBlog.Notifiers.PostPublished,
    MishkaBlog.Notifiers.PostMasterPublished,
    MishkaBlog.Notifiers.NotifySettings
  ]

  # Registers the blog widgets' settings under the Blog tab (a `settings:register` plugin).
  @settings_plugins [
    MishkaBlog.Dashboard.WidgetSettings
  ]

  # Contributes this extension's entry to the admin sidebar (a `sidebar:menus` plugin).
  @sidebar_menus [
    MishkaBlogWeb.SidebarMenu
  ]

  # Installs this extension onto a site when an admin asks for it — the `installer:extension:install`
  # event. Subscribing is also how the installer's own registry learns this extension exists, so
  # there is nothing else to register: see `MishkaCmsCore.Install.Extensions`. The blog's parts of
  # the installer's checklist, its pages and in development its sample data, are an
  # `installer:seed` plugin (`MishkaCmsCore.Install.Seeds`).
  @provision_plugins [
    MishkaBlog.Plugins.Installer,
    MishkaBlog.Plugins.Seed
  ]

  # Adds the blog's posts, categories, tags, bloggers and teams to each site's sitemap (a
  # `seo:sitemap:urls` plugin), names them as kinds of record a page can show (a
  # `runtime:page:records` plugin), and gives each its own head on the page that shows it (a
  # `runtime:page:seo` plugin), and sends a post asked for at an address that is not its own to its
  # own (a `runtime:page:moved` plugin).
  @seo_plugins [
    MishkaBlog.Plugins.SitemapUrls,
    MishkaBlog.Plugins.PageRecords,
    MishkaBlog.Plugins.PageSeo,
    MishkaBlog.Plugins.PostMoved
  ]

  # The blog's settings under the Blog tab (a `settings:register` plugin), the feeds named in the
  # head of a site's pages (a `RootHtml.MetaTags` plugin, see `MishkaBlog.Feeds`), and the post
  # page put where a site's Post address setting says, once it is saved (a
  # `cms_core:setting:after_save` plugin).
  @feed_plugins [
    MishkaBlog.Plugins.BlogSettings,
    MishkaBlog.Plugins.FeedLinks,
    MishkaBlog.Plugins.PostAddress
  ]

  # Each record's share card looked at again after the record is saved, on its own
  # `blog:<resource>:after_save` event, and every card of a site named for a redraw of them all, on
  # `runtime:share_card:targets` (`MishkaCmsCore.Runtime.ShareCard`).
  @share_card_plugins [
    MishkaBlog.Plugins.PostShareCard,
    MishkaBlog.Plugins.CollectionShareCard,
    MishkaBlog.Plugins.TagShareCard,
    MishkaBlog.Plugins.BloggerShareCard,
    MishkaBlog.Plugins.TeamShareCard,
    MishkaBlog.Plugins.ShareCardTargets
  ]

  # Names the components the site's posts draw, the icons they name and the classes they write, so
  # its stylesheet carries them (a `runtime:compile:content_components` plugin).
  @runtime_plugins [
    MishkaBlog.Plugins.ContentComponents
  ]

  # Reads the rows a blog page shows once for its head, its frame and its blocks (a
  # `runtime:page:source` plugin, `MishkaCmsCore.Runtime.PageSource`), hands the `site-main` layout
  # the blog's bar and the languages of the record a blog page shows (a `runtime:page:frame`
  # plugin), and keeps the words that bar looks up from "Remove unused" (a
  # `runtime:translations:used_keys` plugin).
  @frame_plugins [
    MishkaBlog.Plugins.PageSource,
    MishkaBlog.Plugins.PageFrame,
    MishkaBlog.Plugins.TranslationKeys
  ]

  # Counts a post's views: who reads, kept on the connected mount (a `RuntimeLive.OnMount.AfterCompile`
  # plugin), and the view, counted when the post's page is shown (a
  # `RuntimeLive.HandleParams.AfterCompile` plugin) into `MishkaBlog.Views`.
  @view_plugins [
    MishkaBlog.Plugins.PostViewReader,
    MishkaBlog.Plugins.PostViewCount
  ]

  # The blog's writes an agent receipt can be kept for (an `agent:operations` plugin, see
  # `MishkaCmsCore.Agent.Operation`), every action of its resources an agent may call (an
  # `agent:actions` plugin, `MishkaBlog.Plugins.AgentActions`), and its public reads an agent may
  # call with no sign-in through the CMS hub (a `hub:tools` plugin, `MishkaBlog.Plugins.HubTools`),
  # and its published posts as a source Mishka Automation's Knowledge searches where they are (a
  # `knowledge:sources` plugin, `MishkaBlog.Plugins.KnowledgeSources`), and the page a post opens on
  # from its receipt (an `automation:receipt:links` plugin, `MishkaBlog.Plugins.ReceiptLinks`).
  @agent_plugins [
    MishkaBlog.Plugins.AgentOperations,
    MishkaBlog.Plugins.AgentActions,
    MishkaBlog.Plugins.HubTools,
    MishkaBlog.Plugins.KnowledgeSources,
    MishkaBlog.Plugins.ReceiptLinks
  ]

  # Each code block of a post being written is lexed in a task of its own under this supervisor — see
  # `MishkaBlog.Resources.Changes.HighlightCode`.
  @highlight_supervisor {Task.Supervisor, name: MishkaBlog.HighlightSupervisor}

  @doc """
  Every mishka_installer plugin this extension ships, all of which `start/2` supervises. A plugin
  left out of it never registers, so the event it listens on never reaches it.
  """
  @spec plugins() :: [module()]
  def plugins,
    do:
      @dashboard_widgets ++
        @notify_plugins ++
        @settings_plugins ++
        @sidebar_menus ++
        @provision_plugins ++
        @seo_plugins ++
        @feed_plugins ++
        @share_card_plugins ++
        @runtime_plugins ++ @frame_plugins ++ @view_plugins ++ @agent_plugins

  @impl true
  def start(_type, _args) do
    opts = [strategy: :one_for_one, name: MishkaBlog.Supervisor]
    Supervisor.start_link([@highlight_supervisor, MishkaBlog.Views | plugins()], opts)
  end
end
